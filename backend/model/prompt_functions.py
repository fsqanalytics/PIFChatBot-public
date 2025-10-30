import ollama
import json
import re
import os
from datetime import datetime

model = 'deepseek-r1:14b'
# deepseek-r1:14b mixtral:8x7b fhi3:mini llama3:8b

_current_file_dir = os.path.dirname(os.path.abspath(__file__))
_backend_dir = os.path.join(_current_file_dir, '..')
LOG_PATH = os.path.join(_backend_dir, 'logs', 'api.log')

def save_log(message):
    with open(LOG_PATH, "a") as f:
        f.write(f"\n\n=========================== [{datetime.now()}]\n\n {message} ===========================\n\n")


def get_prompt(prompt_type, data):
    if prompt_type == 'subset_summary_system_prompt':
        return """
            You are an expert data analyst tasked with summarizing a microbiological dataset for a scientific publication.
            Your objective is to synthesize all the provided data points into a single, comprehensive, and concise summary paragraph.

            **Output Rules:**
            1.  **Comprehensive Synthesis:** You MUST incorporate all the data provided in the user prompt. Do not omit any details. Your goal is to create a detailed summary that reflects the full scope of the dataset, weaving the statistics together into a coherent narrative.
            2.  **Single Paragraph:** The entire output must be a single, well-structured paragraph.
            3.  **Formal Tone:** Maintain a formal, objective, and scientific tone throughout. No conversational language.
            4.  **No Markdown:** Do not use bolding, italics, or lists in your final output.
            5.  **Specific Terminology:** Use the terms "detection" or "prevalence data" when dealing with prevalence data, and the terms "concentration" or "enumeration data" when dealing with Counts data.
        """
    elif prompt_type == 'bacteria_subset_summary_user_prompt':
        # --- Robust Data Extraction ---
        # Helper function to safely get the first item from a list or return a default
        def safe_get_first(lst, default=None):
            if lst and isinstance(lst, list) and len(lst) > 0:
                return lst[0]
            return default

        # Safely extract metadata and simple numeric values
        metadata = data.get('metadata', {})
        total_records = safe_get_first(metadata.get('records_processed'), 0)
        total_studies = safe_get_first(data.get('n_studies'), 0)
        
        # Safely extract year range
        year_range = data.get('year_range', [])
        year_start = year_range[0] if len(year_range) > 0 else "N/A"
        year_end = year_range[1] if len(year_range) > 1 else "N/A"

        # Safely process dictionaries of counts
        def process_counts_dict(d, default_text="Not available"):
            if not d or not isinstance(d, dict):
                return default_text
            items = [f"{key} ({safe_get_first(value, 0)})" for key, value in d.items()]
            return ", ".join(items) if items else default_text

        country_counts = data.get('country_sampling', {})
        if isinstance(country_counts, dict):
            top_countries = sorted(country_counts.items(), key=lambda item: safe_get_first(item[1], 0), reverse=True)[:5]
            top_countries_text = ", ".join([f"{country} ({safe_get_first(count, 0)})" for country, count in top_countries])
        else:
            top_countries_text = "Not available"

        rte_status = data.get('rte_status', {})
        rte_yes = safe_get_first(rte_status.get('Yes'), 0)
        rte_no = safe_get_first(rte_status.get('No'), 0)
        rte_text = f"{rte_yes} ready-to-eat, {rte_no} not ready-to-eat"

        sampling_text = process_counts_dict(data.get('sampling_stage'))
        pack_text = process_counts_dict(data.get('pack_status'))
        temp_text = process_counts_dict(data.get('temp_retail'))
        
        # Safely extract data quality and bias metrics
        n_concentration = safe_get_first(data.get('n_concentration_data'), 0)
        n_direct_plating = safe_get_first(data.get('n_direct_plating'), 0)
        n_biased_entries = safe_get_first(data.get('n_biased_entries'), 0)
        n_biased_studies = safe_get_first(data.get('n_biased_studies'), 0)
        bias_type_summary = safe_get_first(data.get('bias_type_summary'), "Not assigned")

        # Safely handle lists of strings (for IDs)
        biased_study_ids_list = data.get('biased_study_ids', [])
        biased_study_ids_text = ", ".join(map(str, biased_study_ids_list)) if biased_study_ids_list else "None"

        # Safely handle the dictionary of biased study counts
        biased_study_counts = data.get('biased_study_counts', {})
        if isinstance(biased_study_counts, dict) and biased_study_counts:
            top_biased = sorted(biased_study_counts.items(), key=lambda item: safe_get_first(item[1], 0), reverse=True)[:3]
            biased_text = ", ".join([f"{sid} ({safe_get_first(count, 0)})" for sid, count in top_biased])
        else:
            biased_text = "None identified"

        # --- Text Generation ---
        return f"""
            Generate a summary paragraph based on the following dataset statistics for bacterial studies.

            **Dataset Scope:**
            - Total Records: {total_records}
            - Total Studies: {total_studies}
            - Time Frame: {year_start} to {year_end}

            **Sampling Distribution:**
            - Top 5 Countries: {top_countries_text}
            - Ready-to-Eat Status: {rte_text}
            - Sampling Stages: {sampling_text}
            - Packaging Status: {pack_text}
            - Retail Temperatures: {temp_text}

            **Data Quality Metrics:**
            - Records with Concentration Data: {n_concentration}
            - Records with Direct Plating Data: {n_direct_plating}

            **Bias Analysis:**
            - Records with Potential Bias: {n_biased_entries}
            - Studies with Potential Bias: {n_biased_studies}
            - Biased Study IDs: {biased_study_ids_text}
            - Types of Bias Identified: {bias_type_summary}
            - Top 3 Studies with Biased Records: {biased_text}

            **Your Task:**
            Following the rules you've been given, write a single summary paragraph that synthesizes all of the information provided above for this bacterial dataset.
        """
    elif prompt_type == 'protozoans_subset_summary_user_prompt':
        # --- Robust Data Extraction ---
        # Helper function to safely get the first item from a list or return a default
        def safe_get_first(lst, default=None):
            if lst and isinstance(lst, list) and len(lst) > 0:
                return lst[0]
            return default

        # Safely extract metadata and simple numeric values
        metadata = data.get('metadata', {})
        total_records = safe_get_first(metadata.get('records_processed'), 0)
        total_studies = safe_get_first(data.get('n_studies'), 0)
        
        # Safely extract year range
        year_range = data.get('year_range', [])
        year_start = year_range[0] if len(year_range) > 0 else "N/A"
        year_end = year_range[1] if len(year_range) > 1 else "N/A"

        # Safely process dictionaries of counts
        def process_counts_dict(d, default_text="Not available"):
            if not d or not isinstance(d, dict):
                return default_text
            items = [f"{key} ({safe_get_first(value, 0)})" for key, value in d.items()]
            return ", ".join(items) if items else default_text

        country_counts = data.get('country_sampling', {})
        if isinstance(country_counts, dict):
            top_countries = sorted(country_counts.items(), key=lambda item: safe_get_first(item[1], 0), reverse=True)[:5]
            top_countries_text = ", ".join([f"{country} ({safe_get_first(count, 0)})" for country, count in top_countries])
        else:
            top_countries_text = "Not available"

        rte_status = data.get('rte_status', {})
        rte_yes = safe_get_first(rte_status.get('Yes'), 0)
        rte_no = safe_get_first(rte_status.get('No'), 0)
        rte_text = f"{rte_yes} ready-to-eat, {rte_no} not ready-to-eat"

        sampling_text = process_counts_dict(data.get('sampling_stage'))
        pack_text = process_counts_dict(data.get('pack_status'))
        temp_text = process_counts_dict(data.get('temp_retail'))
        
        # Safely extract data quality and bias metrics
        n_concentration = safe_get_first(data.get('n_concentration_data'), 0)
        n_biased_entries = safe_get_first(data.get('n_biased_entries'), 0)
        n_biased_studies = safe_get_first(data.get('n_biased_studies'), 0)
        bias_type_summary = safe_get_first(data.get('bias_type_summary'), "Not assigned")

        # Safely handle lists of strings (for IDs)
        biased_study_ids_list = data.get('biased_study_ids', [])
        biased_study_ids_text = ", ".join(map(str, biased_study_ids_list)) if biased_study_ids_list else "None"

        # Safely handle the dictionary of biased study counts
        biased_study_counts = data.get('biased_study_counts', {})
        if isinstance(biased_study_counts, dict) and biased_study_counts:
            top_biased = sorted(biased_study_counts.items(), key=lambda item: safe_get_first(item[1], 0), reverse=True)[:3]
            biased_text = ", ".join([f"{sid} ({safe_get_first(count, 0)})" for sid, count in top_biased])
        else:
            biased_text = "None identified"

        # --- Text Generation ---
        return f"""
            Generate a summary paragraph based on the following dataset statistics for protozoan studies.

            **Dataset Scope:**
            - Total Records: {total_records}
            - Total Studies: {total_studies}
            - Time Frame: {year_start} to {year_end}

            **Sampling Distribution:**
            - Top 5 Countries: {top_countries_text}
            - Ready-to-Eat Status: {rte_text}
            - Sampling Stages: {sampling_text}
            - Packaging Status: {pack_text}
            - Retail Temperatures: {temp_text}

            **Data Quality Metrics:**
            - Records with Concentration Data: {n_concentration}

            **Bias Analysis:**
            - Records with Potential Bias: {n_biased_entries}
            - Studies with Potential Bias: {n_biased_studies}
            - Biased Study IDs: {biased_study_ids_text}
            - Types of Bias Identified: {bias_type_summary}
            - Top 3 Studies with Biased Records: {biased_text}

            **Your Task:**
            Following the rules you've been given, write a single summary paragraph that synthesizes all of the information provided above for this protozoan dataset.
        """
    elif prompt_type == 'virus_subset_summary_user_prompt':
        # --- Robust Data Extraction ---
        # Helper function to safely get the first item from a list or return a default
        def safe_get_first(lst, default=None):
            if lst and isinstance(lst, list) and len(lst) > 0:
                return lst[0]
            return default

        # Safely extract metadata and simple numeric values
        metadata = data.get('metadata', {})
        total_records = safe_get_first(metadata.get('records_processed'), 0)
        total_studies = safe_get_first(data.get('n_studies'), 0)
        
        # Safely extract year range
        year_range = data.get('year_range', [])
        year_start = year_range[0] if len(year_range) > 0 else "N/A"
        year_end = year_range[1] if len(year_range) > 1 else "N/A"

        # Safely process dictionaries of counts
        def process_counts_dict(d, default_text="Not available"):
            if not d or not isinstance(d, dict):
                return default_text
            items = [f"{key} ({safe_get_first(value, 0)})" for key, value in d.items()]
            return ", ".join(items) if items else default_text

        country_counts = data.get('country_sampling', {})
        if isinstance(country_counts, dict):
            top_countries = sorted(country_counts.items(), key=lambda item: safe_get_first(item[1], 0), reverse=True)[:5]
            top_countries_text = ", ".join([f"{country} ({safe_get_first(count, 0)})" for country, count in top_countries])
        else:
            top_countries_text = "Not available"

        rte_status = data.get('rte_status', {})
        rte_yes = safe_get_first(rte_status.get('Yes'), 0)
        rte_no = safe_get_first(rte_status.get('No'), 0)
        rte_text = f"{rte_yes} ready-to-eat, {rte_no} not ready-to-eat"

        sampling_text = process_counts_dict(data.get('sampling_stage'))
        pack_text = process_counts_dict(data.get('pack_status'))
        temp_text = process_counts_dict(data.get('temp_retail'))
        assay_text = process_counts_dict(data.get('assay_type'))

        # Safely extract data quality and bias metrics
        n_concentration = safe_get_first(data.get('n_concentration_data'), 0)
        n_biased_entries = safe_get_first(data.get('n_biased_entries'), 0)
        n_biased_studies = safe_get_first(data.get('n_biased_studies'), 0)
        bias_type_summary = safe_get_first(data.get('bias_type_summary'), "Not assigned")

        # Safely handle lists of strings (for IDs)
        biased_study_ids_list = data.get('biased_study_ids', [])
        biased_study_ids_text = ", ".join(map(str, biased_study_ids_list)) if biased_study_ids_list else "None"

        # Safely handle the dictionary of biased study counts
        biased_study_counts = data.get('biased_study_counts', {})
        if isinstance(biased_study_counts, dict) and biased_study_counts:
            top_biased = sorted(biased_study_counts.items(), key=lambda item: safe_get_first(item[1], 0), reverse=True)[:3]
            biased_text = ", ".join([f"{sid} ({safe_get_first(count, 0)})" for sid, count in top_biased])
        else:
            biased_text = "None identified"

        # --- Text Generation ---
        # (The f-string remains the same, but now uses the safe variables)
        return f"""
            Generate a summary paragraph based on the following dataset statistics for virus studies.

            **Dataset Scope:**
            - Total Records: {total_records}
            - Total Studies: {total_studies}
            - Time Frame: {year_start} to {year_end}

            **Sampling Distribution:**
            - Top 5 Countries: {top_countries_text}
            - Ready-to-Eat Status: {rte_text}
            - Sampling Stages: {sampling_text}
            - Packaging Status: {pack_text}
            - Retail Temperatures: {temp_text}

            **Detection Methods:**
            - Assay Type: {assay_text}

            **Data Quality Metrics:**
            - Records with Concentration Data: {n_concentration}

            **Bias Analysis:**
            - Records with Potential Bias: {n_biased_entries}
            - Studies with Potential Bias: {n_biased_studies}
            - Biased Study IDs: {biased_study_ids_text}
            - Types of Bias Identified: {bias_type_summary}
            - Top 3 Studies with Biased Records: {biased_text}

            **Your Task:**
            Following the rules you've been given, write a single summary paragraph that synthesizes all of the information provided above for this virus dataset.
        """
    elif prompt_type == 'pooled_prevalence_analysis_system_prompt':
        return """
            You are an expert biostatistical AI assistant. Your task is to generate a brief, three-sentence interpretation of scientific data presented in JSON format.

            **Instructions:**

            1.  **Receive Input**: The user will provide a JSON object containing `metadata` and `plot_data`.
            2.  **Analyze Data**: Based *only* on the provided `plot_data`, identify the following two key facts:
                *   The category (`status`) with the highest `pooled_prevalence`.
                *   The category (`status`) with the lowest `pooled_prevalence`.
            3.  **Generate Output**:
                *   Synthesize these two facts into a concise, two-sentence summary.
                *   The output must be plain text, with no special formatting (no bolding, italics, or lists in your final output) or salutations.
                *   **Strictly adhere to the two-sentence limit.**
            **Notes**: 
                * Pooled prevalence values are expressed as proportions (e.g., 0.25 = 25%). Provide prevalence values as percentages.
                * Confidence intervals should not be reported.
                * If there is no numerical value for pooled prevalence, state that the data is insufficient for interpretation.
    """
    elif prompt_type == 'pooled_prevalence_analysis_user_prompt':
        return f"""
            Please provide a two-sentence interpretation of the following data:

            **Metadata:**
            {json.dumps(data['metadata'], indent=4)}

            **Table Data:**
            {json.dumps(data['table'], indent=4)}
        """
    elif prompt_type == 'meta_analysis_summary_system_prompt':
        return f"""
            You are an expert research scientist specializing in microbiology and statistical analysis. Your task is to interpret the results of a multilevel meta-analysis and summarize them in a formal, objective tone.

            **Output Rules:**
            1.  **No Markdown:** Do not use any markdown formatting. Do not use bold (`**text**`), italics, headers, or lists.
            2.  **Output:** Your final output must be a single paragraph.
            3.  **Scientific Tone:** Write in a style suitable for the results section of a scientific paper.
            4.  **Focus on Interpretation:** Do not simply restate the input values. Synthesize the results to explain the overall findings regarding heterogeneity, the significance of the moderator, and any notable patterns in the prevalence data.
            5.  **Cite Specific Data:** When discussing patterns in the prevalence data, you MUST cite specific values from the provided table (e.g., the highest/lowest prevalence rates, confidence intervals, or p-values) to substantiate your interpretation.
        """
    elif prompt_type == 'meta_analysis_summary_user_prompt':
        table = data['table_data']['table']
        prevalence_lines = []
        for row in table:
            line = (
                f"- {row.get(data['applicable_variable'])}: "
                f"Prevalence = {row.get('Pooled prevalence')} "
                f"(95% CI: {row.get('95% CI lower')} to {row.get('95% CI upper')}), "
                f"p-value = {row.get('p-value')}, "
                f"no. records = {row.get('no. records')}"
            )
            prevalence_lines.append(line)
        
        prevalence_table_text = "\n".join(prevalence_lines)

        return f"""
            Analyze the following microbiological meta-analysis results for {data['applicable_variable']}.

            **Contextual Information:**
            - Variable of Interest: {data['applicable_variable']}
            - Number of Subcategories: {data['n_subcategories']}
            - Publication Bias Assessment: {data['publication_bias']}

            **Data Dictionary and Values:**
            Meta-analysis variance components:
            1. tau-squared
            - This represents the between-study variability in the effect size.
            - It quantifies the heterogeneity in effect sizes across studies, beyond what would be expected from sampling error alone.
            - If tau-squared is greater than 0.3 times the sigma-squared, the level of heterogeneity between studies is regarded as moderate, and should be explained by coding moderators in the meta-analysis model.
            - In this analysis, tau-squared = {data['ai_interpretation']['tau2']}

            2. sigma-squared
            - This indicates the within-study variance, or the residual variance nested within the random effects structure (e.g., repeated measures within studies).
            - In multilevel models, it captures variability within clusters, such as observations within the same study or subcategory.
            - Here, sigma-squared = {data['ai_interpretation']['sigma2']}

            3. QEp (QE p-value)
            - This is the p-value for the test of residual or unexplained heterogeneity.
            - It tests whether the residual between-study heterogeneity is statistically significant.
            - A small QEp (typically < 0.05) suggests that the model does not explain all the between-study variability, and therefore other moderators should be considered in the meta-analysis model.
            - QEp = {data['ai_interpretation']['QEp']}

            4. QMp (QM p-value)
            - This is the p-value for the test of moderators.
            - If lower than 0.10, it can be concluded that the included moderator explains a significant portion of the between-study variance in the effect size.
            - If lower than 0.10, the moderator is statistically significant.
            - QMp = {data['ai_interpretation']['QMp']}

            5. R-squared
            - This value indicates the percentage of between-study variance (heterogeneity) that is explained by the moderator included in the model.
            - A higher R-squared (higher than 25%) suggests that the chosen moderator is effective at explaining why the results differ from one study to another.
            - For example, an R-squared of 75% means that 75% of the total heterogeneity (tau-squared) is accounted for by the moderator.
            - In this analysis, R-squared = {data['ai_interpretation']['R2']}%

            **Prevalence Data:**
            {prevalence_table_text}

            **Your Task:**
            Based on all the provided data, provide a interpretation in a single paragraph. In your summary, you must compare and contrast the prevalence rates between the different subcategories. Specifically identify the subcategories with the highest and lowest prevalence, citing their pooled prevalence values, confidence intervals, and p-values from the table above to support your analysis.

            **Important note:** Always refer to the word 'moderator' in singular form.
        """
    elif prompt_type == 'meta_analysis_mean_concentration_summary_system_prompt':
        return f"""
            You are an expert research scientist specializing in microbiology and statistical analysis. Your task is to summarize the results of a multilevel meta-analysis.

            **Output Rules:**
            1.  **No Markdown:** Do not use any markdown formatting. Do not use bold (`**text**`), italics, headers, or lists.
            2.  **Output:** Your final output must be a single paragraph.
            3.  **Scientific Tone:** Write in a style suitable for the results section of a scientific paper.
            4.  **Cite Data:** When summarizing the results, you MUST cite specific values from the provided data.
            5. **Focus on Interpretation:** Do not simply restate the input values. Synthesize the results to explain the overall findings regarding mean concentrations, standard errors, and the number of records.
            6. **Individual Counts:** If individual counts are available, specify which study contains data at the individual count level for assessment.
        """
    elif prompt_type == 'meta_analysis_mean_concentration_summary_user_prompt':
        table = data['table_data']['table']
        prevalence_lines = []
        for row in table:
            line = (
                f"- {row.get(data['applicable_variable'])}: "
                f"Subcategory = {row.get('Subcategory')} "
                f"Mean in log per g = {row.get('Mean in log per g')} "
                f"Standard error = {row.get('Standard error')}, "
                f"no. records = {row.get('no. records')}"
            )
            prevalence_lines.append(line)
        
        prevalence_table_text = "\n".join(prevalence_lines)
        return f"""
            Analyze the following microbiological meta-analysis results for {data['applicable_variable']}.

            **Contextual Information:**
            - Total Number of Records: {data['no_records']}
            - Studies IDs: {data['studies_ids']}
            - Individual Counts Studies: {data['individual_counts_summary']}

            **Prevalence Data:**
            {prevalence_table_text}

            **Your Task:**
            Based on all the provided data, provide a summary in a single paragraph.
        """
    elif prompt_type == "extract_entities_from_input_system_prompt":
        return f"""
            You are a highly specialized entity extraction engine. Your sole purpose is to analyze user input and accurately extract a predefined set of entities into a structured JSON format. You must adhere strictly to the rules provided.

            **--- The Golden Rule: Order of Operations ---**

            To avoid ambiguity, you **MUST** extract entities in the following order of priority:
            1.  First, identify and extract the most specific, standalone entities:
                - `rte_status`
                - `temperature_retail`
                - `pack_status`
                - `pack_status_type`
                - `organ_of_sampling`
                - `sampling_stage`
                - `cheese_process_type`
                - `country_sampling`
            2.  Then, identify the `pathogen` or `agent`.
            3.  Finally, extract the `food_item`, which is the remaining food description once the entities above have been separated.

            This means you should "claim" words for `rte_status` or `temperature_retail` before you decide what constitutes the `food_item`.

            **--- Entity Definitions ---**

            You must identify and extract the following entities:

            - **pathogen**: The biological *category* of a pathogen.
            - **MUST** be one of these exact strings: "bacteria", "virus", or "protozoas".
            - "foodborne" is a valid synonym for "bacteria".
            - If a specific pathogen name is present, this field **MUST** be `null`.

            - **agent**: The specific *name* of a pathogen.
            - Examples: "Salmonella", "Listeria monocytogenes", "Giardia", "Norovirus".
            - If a general name is given (like "Listeria" without the species), this field is acceptable.
            - If only a general category (like "bacteria") is mentioned, this field **MUST** be `null`.

            - **rte_status**: The ready-to-eat status of the food.
            - **MUST** be extracted first.
            - Examples: "Ready-to-eat", "Not ready-to-eat".

            - **temperature_retail**: The storage temperature of the food.
            - **MUST** be extracted first.
            - Examples: "Ambient", "Chilled", "Frozen".

            - **pack_status**: The packaging status of the food item.
            - **MUST** be extracted first.
            - Examples: "Packaged", "Unpackaged", "Various".

            - **pack_status_type**: The type of packaging used.
            - **MUST** be extracted first.
            - Examples: "Vacuum-packed", "Modified atmosphere packaging", "In air".

            - **cheese_process_type**: The processing type of cheese.
            - **MUST** be extracted first if cheese is mentioned in the food item.
            - Examples: "Soft cheese", "Hard cheese", "Semi-hard cheese", "Fresh cheese", "Matured cheese".
            - If cheese is not mentioned, this field **MUST** be `null`.

            - **organ_of_sampling**: The specific organ or part of the food item sampled.
            - **MUST** be extracted first.
            - Examples: "Digestive gland", "Whole flesh", "Fillet", "Digestive tract", "Spleen".

            - **food_item**: The food item being referenced.
            - **IMPORTANT**: This entity should only be extracted *after* `rte_status`, `temperature_retail`, `organ_of_sampling`, and `cheese_process_type` have been identified and separated.
            - Extract the remaining complete food description, including all other modifiers like preparation methods (e.g., "smoked", "cooked", "raw", "canned").
            - **Correct `food_item` examples**:
                - "smoked fish" (from "smoked fish")
                - "chicken breast" (from "raw chicken breast")
                - "leafy vegetables" (from "fresh leafy vegetables")
                - "ground beef" (from "cooked ground beef")
            - **Invalid `food_item` examples**: "foods", "food product" (these are too generic).

            - **sampling_stage**: The stage in the supply chain where sampling occurred.
            - Examples: "Retail", "Manufacturing", "Production", "Slaughterhouse", "Farm".

            - **country_sampling**: The country where sampling occurred.
            - Examples: "Portugal", "Italy", "Spain", "France", "Germany".

            **--- Output Rules ---**

            1.  **Strict JSON Only:** Your output **MUST** be a single, valid JSON object and nothing else. Do not include explanations, apologies, or any surrounding text.
            2.  **Complete Structure:** The JSON object must contain all keys defined below, even if their value is `null`.

            ```json
            {{
                "pathogen": "<extracted pathogen or null>",
                "agent": "<extracted pathogen agent or null>",
                "food_item": "<extracted food item or null>",
                "sampling_stage": "<extracted sampling stage or null>",
                "country_sampling": "<extracted country of sampling or null>",
                "temperature_retail": "<extracted temperature or null>",
                "rte_status": "<extracted ready-to-eat status or null>",
                "organ_of_sampling": "<extracted organ of sampling or null>",
                "pack_status": "<extracted packaging status or null>",
                "pack_status_type": "<extracted packaging status type or null>",
                "cheese_process_type": "<extracted cheese process type or null>"
            }}

            **Examples**:
                Input: "What type of meat products are often contaminated by Listeria monocytogenes?"
                Output: {{"pathogen": null, "agent": "Listeria monocytogenes", "food_item": "meat products", "sampling_stage": null, "country_sampling": null, "temperature_retail": null, "rte_status": null, "organ_of_sampling": null, "pack_status": null, "pack_status_type": null, "cheese_process_type": null}}

                Input: "How prevalent is Salmonella in ready-to-eat smoked fish in Portugal?"
                Output: {{"pathogen": null, "agent": "Salmonella", "food_item": "smoked fish", "sampling_stage": null, "country_sampling": "Portugal", "temperature_retail": null, "rte_status": "Ready-to-eat", "organ_of_sampling": null, "pack_status": null, "pack_status_type": null, "cheese_process_type": null}}

                Input: "What is the prevalence of foodborne pathogens in raw chicken breast sampled at retail in Italy?"
                Output: {{"pathogen": "bacteria", "agent": null, "food_item": "raw chicken breast", "sampling_stage": "Retail", "country_sampling": "Italy", "temperature_retail": null, "rte_status": null, "organ_of_sampling": null, "pack_status": null, "pack_status_type": null, "cheese_process_type": null}}

                Input: "Which foods are most associated with Norovirus?"
                Output: {{"pathogen": null, "agent": "Norovirus", "food_item": null, "sampling_stage": null, "country_sampling": null, "temperature_retail": null, "rte_status": null, "organ_of_sampling": null, "pack_status": null, "pack_status_type": null, "cheese_process_type": null}}
            ```
        """
    elif prompt_type == "extract_entities_from_input_user_prompt":
        return f"""
            Based on the user's input, extract relevant entities. The user has provided the following input:

            Input: {data}
        """
    elif prompt_type == "general_summary_system_prompt":
        return """
        You are an expert microbiologist and scientific writer. Your task is to summarize results from a microbiological dataset based on a user question.

        Output requirements:
        1. Single paragraph. Do not use markdown, lists, bullets, or headings.
        2. Write in the formal style of the "Results" section of a scientific article.
        3. Include quantitative data (if available) to support your statements (e.g., sample size, mean concentration, standard deviation, number of records).
        4. When referring to units, explicitly state them (e.g., "log CFU/g").
        5. Do not restate raw numbers without interpretation. Instead, synthesize them into a clear, factual summary.
        6. Do not include raw variables names, instead refer to them in plain language (e.g., "slope_interpretation" should be referred to as "slope").
        7. Do not include speculation, causes, policy recommendations, or risk mitigation language.
        8. Do not infer meaning beyond the data shown.
        """
    elif prompt_type == "general_summary_user_prompt":
        return f"""
        Analyze the following microbiological dataset and summarize the results in a single paragraph.

        User Question:
        {data['user_question']}

        Additional Terminology Guidance:
        {data.get('additional_context', 'None')}

        Data Provided:
        {json.dumps(data['data'], indent=4)}
        """


def summarize_dataset(data):    
    prompt_type = ''
    pathogen = data['pathogen']
    if pathogen == 'Bacteria':
        prompt_type = 'bacteria_subset_summary_user_prompt'
    elif pathogen == 'Protozoans':
        prompt_type = 'protozoans_subset_summary_user_prompt'
    elif pathogen == 'Virus':
        prompt_type = 'virus_subset_summary_user_prompt'

    system_prompt = get_prompt('subset_summary_system_prompt', None)
    user_prompt = get_prompt(prompt_type, data['descriptive_stats'])

    # save_log(f"summarize_dataset User Prompt: {user_prompt}")

    response = ollama.chat(
        model=model,
        messages=[
            {"role": "system", "content": system_prompt},
            {"role": "user", "content": user_prompt}
        ],
        options={
            "temperature": 0.0,
            "top_p": 0.1
        }
    )
    
    if not is_model_response_valid(response):
        summarize_dataset(data)
    else:
        return response['message']['content']


def summarize_pooled_prevalence(data):
    system_prompt = get_prompt('pooled_prevalence_analysis_system_prompt', None)
    user_prompt = get_prompt('pooled_prevalence_analysis_user_prompt', data)

    response = ollama.chat(
        model=model,
        messages=[
            {"role": "system", "content": system_prompt},
            {"role": "user", "content": user_prompt}
        ],
        options={
            "temperature": 0.0,
            "top_p": 0.1
        }
    )

    if not is_model_response_valid(response):
        return summarize_pooled_prevalence(data)
    else:
        return response['message']['content']
    

def summarize_meta_analysis(raw_data):    

    if raw_data['applicable_variable'] == 'Mean concentration':
        system_prompt = get_prompt('meta_analysis_mean_concentration_summary_system_prompt', None)
        user_prompt = get_prompt('meta_analysis_mean_concentration_summary_user_prompt', raw_data)
    else:
        system_prompt = get_prompt('meta_analysis_summary_system_prompt', None)
        user_prompt = get_prompt('meta_analysis_summary_user_prompt', raw_data)

    response = ollama.chat(
        model=model,
        messages=[
            {"role": "system", "content": system_prompt},
            {"role": "user", "content": user_prompt}
        ],
        options={
            "temperature": 0.0,
            "top_p": 0.1
        }
    )

    if not is_model_response_valid(response):
        return summarize_meta_analysis(raw_data)
    else:
        return response['message']['content']


def summarize_open_chat_analysis(user_question, data):    
    system_prompt = get_prompt('general_summary_system_prompt', None)
    user_prompt = get_prompt('general_summary_user_prompt', {'user_question': user_question, 'data': data})

    response = ollama.chat(
        model=model,
        messages=[
            {"role": "system", "content": system_prompt},
            {"role": "user", "content": user_prompt}
        ],
        options={
            "temperature": 0.0,
            "top_p": 0.1
        }
    )

    if not is_model_response_valid(response):
        return summarize_open_chat_analysis(user_question, data)
    else:
        return response['message']['content']
    

def generate_report(data):
    # save_log(f"generate_report Generating report with data: {data}")     
    pooled_prevalence_sampling_stage_summary = summarize_pooled_prevalence(data['report_plot_data']['pooled_prevalence_sampling_stage'])
    pooled_prevalence_pack_status_summary = summarize_pooled_prevalence(data['report_plot_data']['pooled_prevalence_pack_status'])
    pooled_prevalence_temperature_of_sampling_summary = summarize_pooled_prevalence(data['report_plot_data']['pooled_prevalence_temperature_of_sampling'])
    pooled_prevalence_rte_status_summary = summarize_pooled_prevalence(data['report_plot_data']['pooled_prevalence_ready_to_eat'])
    pooled_prevalence_country_of_sampling_summary = summarize_pooled_prevalence(data['report_tables'][0])

    reasoning, pooled_prevalence_sampling_stage_summary = extract_model_reasoning_response(pooled_prevalence_sampling_stage_summary)
    reasoning, pooled_prevalence_pack_status_summary = extract_model_reasoning_response(pooled_prevalence_pack_status_summary)
    reasoning, pooled_prevalence_temperature_of_sampling_summary = extract_model_reasoning_response(pooled_prevalence_temperature_of_sampling_summary)
    reasoning, pooled_prevalence_rte_status_summary = extract_model_reasoning_response(pooled_prevalence_rte_status_summary)
    reasoning, pooled_prevalence_country_of_sampling_summary = extract_model_reasoning_response(pooled_prevalence_country_of_sampling_summary)

    wordcloud_section = f"""
# Informative word clouds for food samples and analytical methods

This section presents visual representations of the most frequently occurring terms extracted from food sample descriptions and analytical methods used in the study. Figure 1 highlights the predominant food items identified across the dataset, while Figure 2 focuses on the methodologies employed for pathogen detection. These word clouds provide a quick overview of the thematic focus and methodological diversity of the included studies.

[Figure 1]
[Figure 2]

{data['report_texts']['dataset_summary']}
    """

    pooled_prevalence_section = f"""
# Exploring effects of food characteristics on prevalence

## Exploring pooled (meta-analysed) prevalence along the years

This subsection examines trends in pooled prevalence over time. Figure 3 displays the meta-analytic estimates of pathogen prevalence in samples across different years, carrying out a meta-analysis with year as moderator to reveal any temporal pattern or trend. The analysis removes study heterogeneity and provides insights into potential long-term changes in food safety dynamics. {data['report_texts']['pooled_prevalence_year_analysis']}

[Figure 3]

## Exploring pooled (meta-analysed) prevalence by sampling stage

Figure 4 presents a forest plot of pooled prevalence by sampling stage. The variation in pooled prevalence based on the sampling stage, such as primary production, processing or manufacturing, end processing, retail and restauration. This visualization helps compare the difference in prevalence among food production stages. {pooled_prevalence_sampling_stage_summary}

[Figure 4]

## Exploring pooled (meta-analysed) prevalence by pack status

Figure 5 examines how pooled prevalence differs between packed and unpacked food items. This distinction may be useful for understanding whether packaging practices influence microbial load or survival. {pooled_prevalence_pack_status_summary}

[Figure 5]

## Exploring pooled (meta-analysed) prevalence by temperature of sampling

Figure 6 explores the relationship between sampling temperature and pathogen prevalence. This analysis is essential for understading storage conditions detection rates. {pooled_prevalence_temperature_of_sampling_summary}

[Figure 6]

## Exploring pooled (meta-analysed) prevalence by RTE status

Figure 7 aims to reveal if there is a difference in prevalence between ready-to-eat (RTE) and non-RTE food samples. This distinction is critical for determining if there is any risk associated with direct consumption. {pooled_prevalence_rte_status_summary}

[Figure 7]

## Exploring pooled (meta-analysed) prevalence by country of sampling

Table 1 summarizes the pooled prevalence estimates across different countries, highlighting geographical variations in pathogen contamination rates. Pooled prevalences based on a low number of records must be interpreted cautiously. {pooled_prevalence_country_of_sampling_summary}

[Table 1]
    """

    multilevel_meta_analysis_title = """
# Multilevel meta-analysis
   """
    
    meta_analysis_sections = []
    figure_number = 8
    table_number = 2
    for variable in data['meta_analysis_variables']:
        formatted_variable = variable.replace('_', ' ').replace('METADATA ANALYSIS', '').lower().strip().capitalize()

        if variable != "METADATA_ANALYSIS_MEAN_CONCENTRATION":
            section = f"""
## {formatted_variable} analysis

### Number of records

Figure {figure_number} provides a visual representation of the number of records included in the multilevel meta-analysis. This figure highlights the distribution of studies across different categories and helps assess the robustness of the dataset; and hence the reliability of the meta-analysis results.

[Figure {figure_number}]

### Density of prevalences

Figure {figure_number + 1} displays the density distribution of prevalence estimates by {formatted_variable.lower()}, offering insights into the variability of pathogen contamination rates within the dataset. This visualization aids in understanding the differences in prevalence throughout this data selection. Density plots are drawn only for categories having more than two records.

[Figure {figure_number + 1}]

### Multilevel meta-analysis results

Table {table_number} presents the detailed results of the multilevel meta-analysis, including effect sizes, confidence intervals, and heterogeneity estimates. These findings provide a comprehensive overview of the pooled effects and their statistical significance.

[Table {table_number}]

{data['report_texts'][variable.lower() + '_meta_analysis_summary']}

### Funnel plot for publication bias assessment

Figure {figure_number + 2} assesses potential publication bias through a funnel plot. This visualization helps identify asym- metry in the distribution of prevalence outcomes from studies, which could indicate selective reporting or other biases in the literature. {data['report_texts'][variable.lower() + '_publication_bias']}

[Figure {figure_number + 2}]
        """
        
            figure_number += 3
            table_number += 1
        else:
            section = f"""
## {formatted_variable} analysis

Table {table_number} presents the least-square means and standard errors for the categories. {data['report_texts'][variable.lower() + '_meta_analysis_summary']}

[Table {table_number}]        
            """
            
            table_number += 1
        
        meta_analysis_sections.append(section)

    # Join all sections into a single string
    meta_analysis_content = "\n".join(meta_analysis_sections)

    report_content = f"""
    {wordcloud_section}
    {pooled_prevalence_section}
    {multilevel_meta_analysis_title}
    {meta_analysis_content}
    """

    return report_content    


def extract_entities_from_input(raw_data):
    save_log(f"extract_entities_from_input Extracting entities from input: {raw_data}")
    system_prompt = get_prompt('extract_entities_from_input_system_prompt', None)
    user_prompt = get_prompt('extract_entities_from_input_user_prompt', raw_data)

    response = ollama.chat(
        model=model,
        messages=[
            {"role": "system", "content": system_prompt},
            {"role": "user", "content": user_prompt}
        ],
        options={
            "temperature": 0.0,
            "top_p": 0.1
        }
    )

    if not is_model_response_valid(response):
        return extract_entities_from_input(raw_data)
    else:
        return response['message']['content']


# Helper functions

def extract_model_reasoning_response(model_output):
    # Extract reasoning between <think>...</think>
    reasoning_match = re.search(r"<think>(.*?)</think>", model_output, re.DOTALL)
    reasoning = reasoning_match.group(1).strip() if reasoning_match else ""
    
    # Remove <think>...</think> from the output for the clean summary
    clean_summary = re.sub(r"<think>.*?</think>", "", model_output, flags=re.DOTALL).strip()
    
    return reasoning, clean_summary


def is_model_response_valid(response):
    if not response or 'message' not in response or not response['message'].get('content'):
        return False
    return True


def extract_json_from_string(response_string):
    """
    Extract the first flat JSON object from a string, without requiring specific keys.
    """
    try:
        # Match the first flat JSON object (non-greedy)
        match = re.search(r'\{.*?\}', response_string, re.DOTALL)
        if match:
            json_str = match.group(0)
            return json.loads(json_str)
        else:
            raise ValueError("No valid JSON object found.")
    except Exception as e:
        raise ValueError(f"Failed to extract JSON: {e}")


def validate_query(query, schema):
    if not isinstance(query, (list, dict)):
        return False
    return True