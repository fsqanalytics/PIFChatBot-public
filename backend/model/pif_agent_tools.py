from typing import List, Dict, Any, Optional, Union, Tuple
from collections import defaultdict, Counter
from scipy.stats import linregress
import numpy as np
import matplotlib.pyplot as plt
import base64
import statistics
import math
import os
import json
import re
import io
import httpx
from datetime import datetime
import backend.model.prompt_functions as prompt_functions
import interfaces.mongodb_interface as mongodb_interface
import interfaces.chroma_interface as chroma_interface

_current_file_dir = os.path.dirname(os.path.abspath(__file__))
_backend_dir = os.path.join(_current_file_dir, '..')
LOG_PATH = os.path.join(_backend_dir, 'logs', 'api.log')

def save_log(message):
    with open(LOG_PATH, "a") as f:
        f.write(f"\n\n=========================== [{datetime.now()}]\n\n {message} ===========================\n\n")

# ---------- Dataset operation tools ----------

import json
import re

def _clean_json_from_model_output(raw_json_str: str) -> dict:
    """
    Cleans and parses a JSON string from the model output.
    This function finds the JSON object within a larger string, cleans it, and parses it.
    """
    # save_log(f"Raw JSON string from model: {raw_json_str}")

    # Find the JSON object within the string. It might be enclosed in ```json ... ```
    # or have other text around it.
    json_match = re.search(r"\{[\s\S]*\}", raw_json_str)
    
    if not json_match:
        # save_log("No JSON object found in the model output.")
        return {}

    cleaned_json_str = json_match.group(0)
    # save_log(f"Cleaned JSON string: {cleaned_json_str}")

    try:
        return json.loads(cleaned_json_str)
    except json.JSONDecodeError as e:
        # save_log(f"Failed to parse model output as JSON: {e}\n" + cleaned_json_str)
        return {}


def _extract_metadata_values(matched_entities: dict) -> dict:
    result = {}

    for key, value in matched_entities.items():
        if isinstance(value, list) and len(value) > 0:
            metadata_output = value[0].get("metadata", {}).get("output")

            # If metadata_output is a key-value pair string like '"Pathogen": "Bacteria"'
            if metadata_output and ":" in metadata_output and not metadata_output.strip().startswith("["):
                try:
                    # Wrap in braces to make it valid JSON and parse it
                    parsed = json.loads("{" + metadata_output + "}")
                    result.update(parsed)  # Merge key-value into result
                except json.JSONDecodeError:
                    print(f"?? Could not parse metadata for key '{key}': {metadata_output}")

            # If metadata_output is a raw JSON or string (like the query pipeline)
            elif metadata_output:
                result[key] = metadata_output

    return result


def _extract_entities_from_input(question: str) -> dict:
    model_output = prompt_functions.extract_entities_from_input(question)
    reasoning, entities_obj = prompt_functions.extract_model_reasoning_response(model_output)
    entities = _clean_json_from_model_output(entities_obj)
    save_log(f"Extracted raw entities: {entities}")

    if entities["pathogen"] is None:
        entities["pathogen"] = entities.get("agent")
    
    matched_entities = chroma_interface.match_entities_to_schema(entities)
    matched_entities = _extract_metadata_values(matched_entities)
    save_log(f"Matched entities after schema alignment: {matched_entities}")

    return matched_entities


async def dataset_load(question: str) -> List[Dict[str, Any]]:
    """
    Load the dataset using MongoDB interface.
    Returns a list of records (dicts).
    """

    matched_entities = _extract_entities_from_input(question)
    save_log(f"Extracted matched entities: {matched_entities}")

    # Extract and remove 'Pathogen' key for collection selection
    collection_name = matched_entities.pop('Pathogen', None)

    if not collection_name:
        save_log("Error: Pathogen not found in extracted entities - cannot determine collection.")
        return []

    # Build the $match query for MongoDB
    query = matched_entities

    # Execute MongoDB query
    dataset = mongodb_interface.execute_mongo_query(query, collection_name)

    # Add back 'Pathogen' to matched_entities
    matched_entities['Pathogen'] = collection_name

    if not dataset:
        return {"dataset": [], "message": "No data found for the given query.", "matched_entities": matched_entities}

    r_api_url = "http://192.168.217.238/stats/data-prep"

    async with httpx.AsyncClient() as client:
        response = await client.post(
            r_api_url,
            json={"dataset": dataset, "pathogen": collection_name},
            headers={"Accept": "application/json"}
        )
        response.raise_for_status()

        return {"dataset": response.json(), "message": "Loaded dataset has " + str(len(response.json())) + " records.", "matched_entities": matched_entities}


def dataset_list_columns(dataset: List[Dict[str, Any]]) -> str:
    """
    Inspects all records in the dataset and returns a sorted, comma-separated string of unique column names.
    """
    if not dataset:
        return ""
    
    all_columns = set()
    for record in dataset:
        all_columns.update(record.keys())
        
    return {"message": ", ".join(sorted(list(all_columns)))}


def dataset_column_description(dataset: List[Dict[str, Any]], column_name: str) -> Dict[str, Any]:
    if not isinstance(column_name, str) or not column_name.strip():
        return {
            "column": column_name,
            "exists_in_dataset": False,
            "description": None,
            "sample_values": [],
            "error": "column_name must be a non-empty string"
        }

    col = column_name.strip()
    exists = any(col in record for record in dataset) if dataset else False

    # Gather up to 5 distinct non-null sample values
    seen = []
    if exists:
        for rec in dataset:
            if col in rec:
                val = rec[col]
                if val is not None and val not in seen:
                    seen.append(val)
                if len(seen) >= 5:
                    break

    pif_columns = {
        "StudyID": "Study identifier",
        "CountrySampling": "Country where food samples were obtained",
        "CountryOrigin": "Country of origin of the food sample",
        "Category": "Type of food",
        "SubCategory": "Type of food",
        "FoodClass": "Type of food",
        "FoodSubClass": "Type of food",
        "FoodClassSpecie": "Type of food",
        "CheeseProcessType": "Processing type of cheese, when the food sample is cheese",
        "OtherWaterType": "Type of unbottled water other than tap or well water",
        "OrganSampled": "Organ sampled for microbiological analysis when the food sampled is fish, molluscs, crustaceans, or meat during mid-processing",
        "PackStatus": "Packaging of the food",
        "PackStatusType": "Packaging of the food",
        "SamplingStage": "Stage of the food chain from which the sample was taken",
        "SamplingStage2": "Stage of the food chain from which the sample was taken",
        "RTE": "Status of the food sample being ready-to-eat, or non-ready-to-eat",
        "TempRetail": "Temperature class of the food when sampled",
        "EssayDetType": "Microbiological assay carried out to determine prevalence",
        "EssayDet": "Microbiological assay carried out to determine prevalence",
        "EssayDetClass": "Microbiological assay carried out to determine prevalence",
        "EssayEnumType": "Microbiological assay carried out to determine concentration",
        "EssayEnum": "Microbiological assay carried out to determine concentration",
        "EssayEnumClass": "Microbiological assay carried out to determine concentration",
        "Agent": "Pathogen detected and/or quantified in the food sample",
        "Serotype_Serovar": "Serotype, serovar or any other distinct variation within a pathogenic bacterium",
        "Genotype": "Genotype of Hepatovirus A or Orthohepevirus A",
        "Subgenotype": "Subgenotype of Hepatovirus A or Orthohepevirus A",
        "SubTypeNewGenogroup": "Subtype genogroup according to the new and the old classifications of norovirus",
        "SubTypeNewGenotype": "Subtype genotype according to the new and the old classifications of norovirus",
        "EssayIdentificationType": "Assay of identification",
        "EssayInfectivityType": "Assay of infectivity",
        "EssayInfectivityTypeClass": "Assay of infectivity",
        "EssayInfectivityTypeClass2": "Assay of infectivity",
        "Specie": "Specie of the parasite",
        "SubTypeNew": "Subtypes according to the new and old classifications for Toxoplasma and Giardia",
        "EssaySamplePrep": "Assay for sample preparation",
        "EssayIdentificationTypeClass": "Assay of identification for parasites",
        "EssayIdentificationTypeClass2": "Assay of identification for parasites",
        "SamplingStartMonth": "Start month of the sampling",
        "SamplingEndMonth": "End month of the sampling",
        "HostFamily": "Family of host or marine food specie, if provided",
        "HostGenus": "Genus of the host or marine food specie, if provided",
        "HostSpecie": "Specie of the host or marine food specie, if provided",
        "OtherCommercialName": "Other commercial name of the host or marine food specie, if provided",
        "FAOArea": "Fishing geographical area,, according to FAO (2020)",
        "FAOSubarea": "Fishing geographical subarea, according to FAO (2020)",
        "FAODivision": "Fishing geographical division, according to FAO (2020)",
        "FAOSubdivision": "Fishing geographical subdivision, according to FAO (2020)",
        "GeoLatitude": "Coordinates latitude of fishing",
        "GeoLongitude": "Coordinates longitude of fishing",
        "GeoLabel": "Geographical label for further information on the area of fishing",
        "ProductionMethod": "Method of production of fisheries referring to aquaculture or wild",
        "SampleWUnit": "Unit of the analytical sample amount",
        "TotalUnitsTested": "Number of total samples submitted to analysis",
        "BiasPotential": "Status of potential for bias of the outcome associated to the sample",
        "BiasType": "Type of bias, if there is potential for bias",
        "Reason": "Reason for the choice of the type of bias",
        "Comments": "Any other comments relevant for internal validation assessment",
        "SampleWDet": "Amount of analytical sample used in the detection essay",
        "SampleWEnum": "Amount of analytical sample used in the enumeration essay",
        "Confirmation": "Confirmation of the pathogen",
        "LoD": "Limit of detection of the detection/enrichment method",
        "DetecEnrichment": "Number of positives samples after enrichment",
        "NSamplesIsolated": "Number of samples with isolated strains",
        "LoQ": "Limit of quantification of the enumeration method",
        "GreaterLoQ": "Number of samples with counts greater than LoQ or positive samples in direct plating",
        "LowerLoQ": "Number of samples with counts lower than LoQ or non-quantifiable samples in direct plating",
        "MeanConc": "Mean concentration value in log CFU per SampleWUnit",
        "StDev": "Standard deviation value in log CFU per SampleWUnit",
        "CountsModel": "Approach used to estimate the mean concentration",
        "Detected": "Number of samples where the target virus was detected",
        "AreResultsCorrected": "Status of results corrected for extraction/recovery",
        "AreResultsGiven": "Status of the results given after drying of samples",
        "AreResultsExtrapolated": "Status of the results given in digestive tissue or extrapolated to whole flesh",
        "CountsUnit": "Unit in which the counts are expressed",
        "TotalExam": "Total samples for infectivity exam",
        "Infectivity": "Percentual infectivity",
        "ExtractionEfficiencyNature": "Nature of extraction efficiency",
        "ExtractionEfficiencyValue": "Extraction efficiency or process control virus recovery",
        "ExtractionEfficiencyRange": "Range of extraction efficiency",
        "Replication": "Level of replication, referring to single analysis, duplicate or triplicate",
        "CT_Warning": "Warning that at least one quantitative result is kept with threshold cycle greater than 39",
        "NSamplesEnum": "Total units tested for enumeration, if different from the total units tested for prevalence",
        "Basis": "Basis in which the results are reported, either wet basis or dry basis",
        "Recovery": "Percentual recovery of the parasite with the method used",
        "NSamplesForID": "Number of samples used for identification to (mostly) species level",
        "EnumResultsType": "Type of enumeration results referring to either abundance or intensity"
    }

    # Attempt to find description from predefined list
    description = pif_columns.get(col)
    if description:
        final_description = description
    else:
        final_description = f"Column {col} is not present in the PIF structure."

    result = {
        "column": col,
        "exists_in_dataset": exists,
        "description": final_description,
        "sample_values": seen
    }

    # return result as string
    result_summary = f"Description: {result['description']}<br>Sample Values: {result['sample_values']}"

    return {"message": result_summary}


async def dataset_summary(dataset: List[Dict[str, Any]], collection_name: str) -> Dict[str, Any]:
    save_log(f"Summarizing dataset for pathogen: {collection_name} with {len(dataset)} records.")
    r_api_url = "http://192.168.217.238/stats/descriptive-stats"

    async with httpx.AsyncClient() as client:
        response = await client.post(
            r_api_url,
            json={"dataset": dataset, "pathogen": collection_name},
            headers={"Accept": "application/json"}
        )
        response.raise_for_status()
        save_log(f"Descriptive summary received: {response.json()}")
        model_output = prompt_functions.summarize_dataset({"descriptive_stats": response.json(), "pathogen": collection_name})
        reasoning, summary = prompt_functions.extract_model_reasoning_response(model_output)
        return {"message": summary, "data": response.json()}


def dataset_unique_values(dataset: List[Dict[str, Any]], column_name: str):
    """
    Return a list of unique non-null values for the specified column_name.
    No sorting enforced; preserves first-seen order.
    """
    if not dataset:
        return []
    seen = []
    for d in dataset:
        if column_name in d and d[column_name] is not None and d[column_name] not in seen:
            seen.append(d[column_name])
    return {"message": ", ".join(seen)}


def dataset_records_by_group(dataset: List[Dict[str, Any]], column_name: str) -> str:
    """
    Builds a string of distinct values and their counts from a specified column.
    Format: "value1 (count1), value2 (count2), ..."
    """
    counts = {}
    for d in dataset:
        key = d.get(column_name)
        if key is not None:
            counts[key] = counts.get(key, 0) + 1
    
    # Format each key-value pair and join them with a comma
    formatted_items = [f"{key} ({count})" for key, count in counts.items()]
    return {"message": ", ".join(formatted_items)}


# ---------- MVP tool implementations ----------

def _safe_float(x: Any) -> Optional[float]:
    try:
        if x is None:
            return None
        if isinstance(x, (int, float)):
            return float(x)
        s = str(x).strip()
        if s == "":
            return None
        # remove commas
        s = s.replace(",", "")
        return float(s)
    except Exception:
        return None


def _get_study_year_range(study_ids: List[str]) -> Optional[str]:
    years = []
    # Regex to find a 4-digit number (\d{4}) at the end of the string ($).
    year_pattern = re.compile(r'(\d{4})$')

    for study_id in study_ids:
        match = year_pattern.search(study_id)
        if match:
            years.append(int(match.group(1)))

    if not years:
        return None

    min_year = min(years)
    max_year = max(years)

    if min_year == max_year:
        return str(min_year)
    else:
        return f"{min_year}-{max_year}"


async def get_prevalence_by_food(question: str) -> Dict[str, Any]:
    """Return prevalence statistics for a pathogen in a given food category, using precomputed prevalence column if available."""
    response = await dataset_load(question)

    if not response["dataset"]:
        return {
            "message": "No data found for the given query.",
            "matched_entities": response.get("matched_entities", {}),
            "data": {
                "pathogen": None,
                "food_category": None,
                "country_filter": None,
                "n_records": 0,
                "mean_prevalence_pct": None,
                "examples": []
            }
        }

    dataset = response["dataset"]
    matched_entities = response["matched_entities"]
    agent = matched_entities.get("Agent")
    food_category = matched_entities.get("Category") or matched_entities.get("SubCategory") or matched_entities.get("FoodClass") or matched_entities.get("FoodSubClass")
    country = matched_entities.get("CountrySampling")

    weighted_sum = 0
    total_samples = 0

    for r in dataset:
        p = _safe_float(r.get("Prevalence"))
        t = _safe_float(r.get("TotalUnitsTested"))
        if p is not None and t is not None:
            weighted_sum += p * t
            total_samples += t

    mean_prevalence_pct = None
    if total_samples > 0:
        mean_prevalence_pct = round(100 * weighted_sum / total_samples, 4)

    unique_study_ids = set(r.get("StudyID") for r in dataset if r.get("StudyID"))
    study_year_range = _get_study_year_range(list(unique_study_ids)) if unique_study_ids else None

    examples = []
    for r in dataset[:10]:
        examples.append({
            "StudyID": r.get("StudyID"),
            "Agent": r.get("Agent"),
            "Category": r.get("Category"),
            "SubCategory": r.get("SubCategory"),
            "Detected": r.get("Detected"),
            "TotalUnitsTested": r.get("TotalUnitsTested")
        })

    model_output = prompt_functions.summarize_open_chat_analysis(question, {
        "additional_context": (
            "Terminology definitions for accurate reporting: "
            "'agent' refers to the specific microorganism under study. "
            "'food_category' refers to the type or category of food analyzed. "
            "'country_filter' refers to the geographical region of interest. "
            "'mean_prevalence_pct' is the weighted mean prevalence percentage of the agent in the specified food category across all records that matched the user question. "
            "'n_records' is the total number of database records matching the query. "
            "'total_samples' is the sum of all individual samples tested across those records. "
            "'study_ids' is the list of unique study identifiers (StudyID) associated with the retrieved records. "
            "'study_year_range' represents the earliest and latest years among those studies, indicating the temporal coverage of the data. "
            "'examples' provides up to 10 representative records from the dataset, showing key fields such as StudyID, Agent, Category, Detected, and TotalUnitsTested, which illustrate the type of data used for the calculation. "
            "Always use the terms 'agent' and 'food_category' exactly as written."
        ),
        "agent": agent,
        "food_category": food_category,
        "country_filter": country,
        "mean_prevalence_pct": mean_prevalence_pct,
        "n_records": len(dataset),
        "total_samples": total_samples,
        "study_ids": list(unique_study_ids),
        "study_year_range": study_year_range,
        "examples": examples,
    })

    reasoning, summary = prompt_functions.extract_model_reasoning_response(model_output)

    return {
        "dataset": dataset,
        "message": summary,
        "matched_entities": matched_entities,
        "data": {
            "agent": agent,
            "food_category": food_category,
            "country_filter": country,
            "mean_prevalence_pct": mean_prevalence_pct,
            "n_records": len(dataset),
            "total_samples": total_samples,
            "study_ids": list(unique_study_ids),
            "study_year_range": study_year_range,
            "examples": examples
        }
    }


async def get_concentration_stats(question: str) -> Dict[str, Any]:
    """Return concentration statistics (MeanConc, StDev) for a pathogen-food pair.

    This function computes the simple mean of reported MeanConc values across
    matching records and returns count, mean, stdev (sample), and unit.
    """
    response = await dataset_load(question)

    if not response["dataset"]:
        return {
            "message": "No data found for the given query.",
            "matched_entities": response.get("matched_entities", {}),
            "data": {
                "pathogen": None, 
                "food_category": None,
                "n_records": 0,
                "count": 0,
                "mean_MeanConc": None,
                "mean_StDev_reported": None,
                "counts_unit": None
            }
        }

    dataset = response["dataset"]
    matched_entities = response["matched_entities"]
    pathogen = matched_entities.get("Agent")
    food_category = matched_entities.get("Category") or matched_entities.get("SubCategory") or matched_entities.get("FoodClass") or matched_entities.get("FoodSubClass")

    values = []
    units = Counter()
    matched = 0

    for r in dataset:
        mc = _safe_float(r.get("Count_MeanConc"))
        sd = _safe_float(r.get("Count_StDev"))
        unit = r.get("SampleWUnit")
        if mc is not None:
            values.append(mc)
        if unit:
            units[str(unit)] += 1
        matched += 1

    if not values:
        return {
            "message": f"No concentration data available for pathogen '{pathogen}' in food category '{food_category}'.",
            "matched_entities": matched_entities,
            "data": {
                "pathogen": pathogen,
                "food_category": food_category,
                "n_records": matched,
                "count": 0,
                "mean_MeanConc": None,
                "mean_StDev_reported": None,
                "counts_unit": None
            }
        }

    mean_val = statistics.mean(values)
    stdev_val = statistics.stdev(values) if len(values) > 1 else 0.0

    most_common_unit = units.most_common(1)[0][0] if units else None

    model_output = prompt_functions.summarize_open_chat_analysis(question, {
        "additional_context": (
            "Terminology definitions for accurate reporting: "
            "'pathogen' refers to the specific microorganism under study. "
            "'food_category' refers to the type or category of food analyzed. "
            "'n_records' is the total number of database records matching the query. "
            "'count' is the number of records (out of 'n_records') that report a mean concentration. "
            "'mean_MeanConc' is the average mean concentration of the pathogen across all available records, expressed in log CFU/{unit}. "
            "'mean_StDev_reported' is the average reported standard deviation of those concentration values, also expressed in log CFU/{unit}. "
            "Always use the terms 'pathogen' and 'food_category' exactly as written."
        ),
        "pathogen": pathogen,
        "food_category": food_category,
        "n_records": matched,
        "count": len(values),
        "mean_MeanConc": round(mean_val, 4),
        "mean_StDev_reported": round(stdev_val, 4),
        "counts_unit": most_common_unit
    })

    reasoning, summary = prompt_functions.extract_model_reasoning_response(model_output)

    return {
        "dataset": dataset,
        "message": summary,
        "matched_entities": matched_entities,
        "data": {
            "pathogen": pathogen,
            "food_category": food_category,
            "n_records": matched,
            "count": len(values),
            "mean_MeanConc": round(mean_val, 4),
            "mean_StDev_reported": round(stdev_val, 4),
            "counts_unit": most_common_unit
        }
    }


async def get_food_sources_for_pathogen(question: str) -> Dict[str, Any]:
    """List food categories/subcategories where the pathogen was detected, sorted by frequency."""
    response = await dataset_load(question)

    if not response["dataset"]:
        return {
            "message": "No data found for the given query.",
            "matched_entities": response.get("matched_entities", {}),
            "data": {
                "pathogen": None,
                "top_foods": [],
            }
        }

    dataset = response["dataset"]
    matched_entities = response["matched_entities"]
    pathogen = matched_entities.get("Agent")

    counter = Counter()

    for r in dataset:
        cat = r.get("Category")
        sub = r.get("SubCategory")
        label = f"{cat} -- {sub}" if sub else cat
        counter[label] += 1

    results = [{"food": k, "count": v} for k, v in counter.most_common(5)]

    model_output = prompt_functions.summarize_open_chat_analysis(question, {
        "additional_context": (
            "'pathogen' refers to the microorganism of interest. "
            "'top_foods' is a ranked list (maximum 5 entries) of food categories or subcategories in which the pathogen was investigated, "
            "sorted in descending order by the number of records found. "
            "Don't use the term 'occurrences'; instead, use 'records' to indicate how many records reported the pathogen in each food category. "
            "Don't use the term 'most associated'; instead, use 'investigated'. "
        ),
        "pathogen": pathogen,
        "top_foods": results
    })

    reasoning, summary = prompt_functions.extract_model_reasoning_response(model_output)

    return {
        "dataset": dataset,
        "message": summary,
        "matched_entities": matched_entities,
        "data": {
            "pathogen": pathogen,
            "top_foods": results
        }
    }


def _wilson_ci(p: float, n: int, z: float = 1.96):
    """Compute Wilson confidence interval for a proportion p with sample size n."""
    if n == 0:
        return None, None
    denominator = 1 + (z**2) / n
    centre = p + (z**2) / (2 * n)
    margin = z * math.sqrt((p * (1 - p) + (z**2) / (4 * n)) / n)
    lower = (centre - margin) / denominator
    upper = (centre + margin) / denominator
    return max(0.0, lower), min(1.0, upper)


async def trend_analysis(question: str, start_year: int, end_year: int) -> Dict[str, Any]:
    """Compute prevalence trend with CI, regression line, slope interpretation, and significance test."""
    save_log(f"Performing trend analysis for question: {question} from {start_year} to {end_year}")
    response = await dataset_load(question)

    if not response["dataset"]:
        return {
            "message": "No data found for the given query.",
            "matched_entities": response.get("matched_entities", {}),
            "data": {
                "pathogen": None,
                "food_category": None,
                "start_year": start_year,
                "end_year": end_year,
                "series": [],
                "slope_per_year": None,
                "slope_p_value": None,
                "slope_significance": "insufficient data",
                "slope_interpretation": "insufficient data",
                "plot_base64": None
            }
        }

    dataset = response["dataset"]
    matched_entities = response["matched_entities"]
    pathogen = matched_entities.get("Agent")
    food_category = (
        matched_entities.get("Category")
        or matched_entities.get("SubCategory")
        or matched_entities.get("FoodClass")
        or matched_entities.get("FoodSubClass")
    )

    by_year = defaultdict(lambda: {"prevalence_sum": 0.0, "weight_sum": 0.0, "detected": 0, "total": 0})

    # --- Aggregate data ---
    for r in dataset:
        y = _safe_float(r.get("Year"))
        if y is None:
            continue

        # Only filter by year if start/end_year are provided
        if start_year is not None and y < start_year:
            continue
        if end_year is not None and y > end_year:
            continue

        p = _safe_float(r.get("Prevalence"))
        t = _safe_float(r.get("TotalUnitsTested"))

        if p is not None and t is not None:
            by_year[y]["prevalence_sum"] += p * t
            by_year[y]["weight_sum"] += t

        d = _safe_float(r.get("Detected")) or _safe_float(r.get("DetecEnrichment"))
        if d is not None:
            by_year[y]["detected"] += d
        if t is not None:
            by_year[y]["total"] += t
    
    # If start_year or end_year not provided, infer from data
    if start_year is None:
        start_year = int(min(by_year.keys())) if by_year else None
    if end_year is None:
        end_year = int(max(by_year.keys())) if by_year else None

    # --- Compute per-year prevalence with Wilson CI ---
    series = []
    for y in sorted(by_year.keys()):
        entry = by_year[y]
        detected = entry["detected"]
        total = entry["total"]

        if total == 0:
            prevalence = None
            ci_lower, ci_upper = None, None
        else:
            prevalence = (
                entry["prevalence_sum"] / entry["weight_sum"] if entry["weight_sum"] > 0 else detected / total
            )
            ci_lower, ci_upper = _wilson_ci(prevalence, total)

        series.append({
            "year": int(y),
            "total_samples": int(total),
            "detected": int(detected),
            "prevalence_pct": round(prevalence * 100, 4) if prevalence is not None else None,
            "ci_lower_pct": round(ci_lower * 100, 4) if ci_lower is not None else None,
            "ci_upper_pct": round(ci_upper * 100, 4) if ci_upper is not None else None
        })

    # --- Compute summary statistics before summarization ---
    total_samples_all = sum(s["total_samples"] for s in series if s["total_samples"] is not None)
    mean_samples_per_year = total_samples_all / len(series) if series else 0

    # Compute mean prevalence and range
    prevalence_values = [s["prevalence_pct"] for s in series if s["prevalence_pct"] is not None]
    mean_prevalence = np.mean(prevalence_values) if prevalence_values else None
    min_prevalence = np.min(prevalence_values) if prevalence_values else None
    max_prevalence = np.max(prevalence_values) if prevalence_values else None


    # --- Compute slope (trend) + p-value ---
    slope = None
    slope_p_value = None
    slope_significance = "insufficient data"
    slope_interpretation = "insufficient data"
    regression_line = None

    if len(series) >= 2:
        xs = np.array([s["year"] for s in series], dtype=float)
        ys = np.array([(s["prevalence_pct"] if s["prevalence_pct"] is not None else 0.0) for s in series], dtype=float)

        try:
            # Linear regression with p-value
            result = linregress(xs, ys)
            slope = float(result.slope)
            slope_p_value = float(result.pvalue)
            regression_line = result.slope * xs + result.intercept

            # Significance interpretation
            slope_significance = "significant" if slope_p_value < 0.05 else "not significant"

            # Smart slope interpretation
            if slope > 0.05:
                slope_interpretation = f"increasing ({slope_significance})"
            elif slope < -0.05:
                slope_interpretation = f"decreasing ({slope_significance})"
            else:
                slope_interpretation = f"stable ({slope_significance})"

        except Exception as e:
            save_log(f"Linear regression failed: {e}")

    # --- Generate plot ---
    plot_base64 = None
    try:
        years = [s["year"] for s in series]
        prevalences = [s["prevalence_pct"] for s in series]
        ci_lower = [s["ci_lower_pct"] for s in series]
        ci_upper = [s["ci_upper_pct"] for s in series]

        plt.figure(figsize=(8, 5))
        plt.fill_between(years, ci_lower, ci_upper, color="teal", alpha=0.2, label="95% CI (Wilson)")
        plt.scatter(years, prevalences, color='teal', label='Observed prevalence (%)', zorder=3)
        plt.plot(years, prevalences, color='teal', alpha=0.5, linestyle='--', zorder=2)

        if regression_line is not None:
            plt.plot(xs, regression_line, color='crimson', linestyle='-', linewidth=2, label='Trend line')

        plt.title(f"Prevalence Trend of {pathogen or 'Pathogen'} in {food_category or 'Food'} ({start_year}-{end_year})")
        plt.xlabel("Year")
        plt.ylabel("Prevalence (%)")
        plt.grid(True, linestyle='--', alpha=0.6, zorder=1)
        plt.legend()

        buf = io.BytesIO()
        plt.savefig(buf, format="png", bbox_inches='tight')
        buf.seek(0)
        plot_base64 = base64.b64encode(buf.read()).decode('utf-8')
        buf.close()
        plt.close()
    except Exception as e:
        save_log(f"Plot generation failed: {e}")

    reasoning, summary = prompt_functions.extract_model_reasoning_response(
        prompt_functions.summarize_open_chat_analysis(question, {
            "additional_context": (
                "'pathogen' and 'food_category' are the correct scientific terms and must be used as written. "
                "'start_year' and 'end_year' indicate the time period covered by the analysis. "
                "'series' is a list of yearly observations showing the prevalence of the pathogen in the food category. "
                "'total_samples_all' is the total number of samples analyzed across all years in the series. "
                "'mean_samples_per_year' is the average number of samples analyzed per year over the period. "
                "'mean_prevalence' is the average observed prevalence (%) across all years. "
                "'min_prevalence' and 'max_prevalence' are the minimum and maximum annual prevalence values observed. "
                "'detected' is the number of positive samples, and 'prevalence_pct' is the observed prevalence as a percentage. "
                "'ci_lower_pct' and 'ci_upper_pct' are the bounds of the 95% confidence interval using the Wilson method. "
                "'slope_per_year' is the annual change in prevalence (percentage points per year) from a linear regression. "
                "'slope_p_value' is the p-value for the slope, with p < 0.05 indicating statistical significance. "
                "'slope_significance' is 'significant' or 'not significant'. "
                "'slope_interpretation' qualitatively describes the trend as 'increasing', 'decreasing', or 'stable'. "
                "The results describe temporal prevalence trends within the given period, without implying causality."
            ),
            "pathogen": pathogen,
            "food_category": food_category,
            "start_year": start_year,
            "end_year": end_year,
            "series": series,
            "total_samples_all": total_samples_all,
            "mean_samples_per_year": round(mean_samples_per_year, 2),
            "mean_prevalence": round(mean_prevalence, 2) if mean_prevalence is not None else None,
            "min_prevalence": round(min_prevalence, 2) if min_prevalence is not None else None,
            "max_prevalence": round(max_prevalence, 2) if max_prevalence is not None else None,
            "slope_per_year": slope,
            "slope_p_value": slope_p_value,
            "slope_significance": slope_significance,
            "slope_interpretation": slope_interpretation
        })
    )

    return {
        "dataset": dataset,
        "message": summary,
        "matched_entities": matched_entities,
        "data": {
            "pathogen": pathogen,
            "food_category": food_category,
            "start_year": start_year,
            "end_year": end_year,
            "series": series,
            "total_samples_all": total_samples_all,
            "mean_samples_per_year": round(mean_samples_per_year, 2),
            "mean_prevalence": round(mean_prevalence, 2) if mean_prevalence is not None else None,
            "min_prevalence": round(min_prevalence, 2) if min_prevalence is not None else None,
            "max_prevalence": round(max_prevalence, 2) if max_prevalence is not None else None,
            "slope_per_year": slope,
            "slope_p_value": slope_p_value,
            "slope_significance": slope_significance,
            "slope_interpretation": slope_interpretation,
            "plot_base64": plot_base64
        }
    }


# ---------- Others tools ----------

def fallback_tool_response() -> Dict[str, Any]:
    return {"message": "I'm sorry, but I cannot answer that question with the available tools or it is out of PIF questions scope. Check out the documentation on the <strong>top-right tools icon</strong> <i class=\"fas fa-tools\"></i> for more information."}

# Export list (allows "from ... import *" to bring only these public names)
__all__ = [
    "dataset_list_columns",
    "dataset_column_description",
    "dataset_load",
    "dataset_summary", 
    "dataset_unique_values", 
    "dataset_records_by_group",
    "get_prevalence_by_food",
    "get_concentration_stats",
    "get_food_sources_for_pathogen",
    "trend_analysis",
    "fallback_tool_response"
]