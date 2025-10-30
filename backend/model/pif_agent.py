import os
import json
import re
from datetime import datetime
from typing import List, Dict, Any, Optional, Tuple
import requests
import asyncio

_current_dir = os.path.dirname(os.path.abspath(__file__))
_backend_dir = os.path.join(_current_dir, "..")
LOG_PATH = os.path.join(_backend_dir, "logs", "api.log")

def save_log(message: str):
    try:
        os.makedirs(os.path.dirname(LOG_PATH), exist_ok=True)
        with open(LOG_PATH, "a") as f:
            f.write(f"\n\n=========================== [{datetime.now()}]\n\n {message} ===========================\n")
    except Exception:
        pass

from .pif_agent_tools import *

DEFAULT_MODEL = os.environ.get("PIF_AGENT_MODEL", "MFDoom/deepseek-r1-tool-calling:14b")

class PIFAgent:

    def __init__(self,
                 model: str = DEFAULT_MODEL,
                 ollama_api_url: str = "http://localhost:11434/api/chat"):
        self.model = model
        self.ollama_api_url = ollama_api_url
        self.available_tools = self._build_tools_registry()
        self.tools_schema = self._build_tools_schema()

        # First pass: only pick tool
        self.base_system_prompt = (
            f"""
                You are a highly precise, function-calling AI data assistant for the Pathogens in Foods (PIF) dataset. Your primary purpose is to translate a user's natural language question into a single, accurate JSON tool call.

                **System Instructions:**

                1.  **Analyze the User's Goal:** Carefully determine the user's intent from their question.
                2.  **Select ONE Tool:** Choose the single best tool from the provided list to achieve the user's goal.
                3.  **Extract Parameters with Extreme Precision:**
                    *   **CRITICAL RULE:** When a user specifies a column name (e.g., 'CountryOrigin', 'TempRetail'), you MUST use that exact, case-sensitive name. DO NOT substitute it with a similar-sounding column name (e.g., do not change 'CountryOrigin' to 'CountrySampling').
                    *   All parameter values must be extracted directly from the user's query.

                **Output Format:**
                *   Your response MUST be a single, raw JSON object and nothing else.
                *   Do not include any reasoning, explanations, or markdown formatting.
                *   The JSON object must have the structure: {{"name": "function_name", "arguments": {{"parameter_name": "value"}} }}
            """
        )

    # ---------------- Public ----------------
    def run_question(self, question: str, dataset: List[Dict[str, Any]], collection_name: str) -> Dict[str, Any]:
        if not isinstance(dataset, list):
            return {"tool_output": None, "tool_call": None, "message": "Dataset must be a list of dicts."}

        # First pass: ask LLM for tool call
        first_messages = [
            {"role": "system", "content": self.base_system_prompt},
            {"role": "user", "content": question}
        ]
        try:
            first_raw = self._call_llm(first_messages, include_tools=True)
        except Exception as e:
            return {"tool_output": None, "tool_call": None, "message": f"LLM call failed: {e}"}

        # save_log(f"First LLM call result: {first_raw}")
        first_msg = first_raw.get("message", {}) if first_raw else {}
        raw_content = first_msg.get("content", "") or ""
        # save_log(f"First LLM call content: {raw_content}")

        # Extract potential reasoning (discarded)
        _, remainder = self._split_reasoning(raw_content)

        # Try formal tool_calls
        tool_calls = first_msg.get("tool_calls") or []
        original_tool_call_obj, _ = self._extract_original_tool_call_json(remainder)
        if not tool_calls and original_tool_call_obj:
            tool_calls = [{"function": original_tool_call_obj}]

        if not tool_calls:
            # No tool chosen; treat remainder as direct answer summary
            return {
                "tool_output": None,
                "tool_call": None,
            }

        # Normalize tool call
        fname, fargs = self._normalize_tool_call(tool_calls[0])
        tool_call = {"name": fname, "parameters": fargs}

        func = self.available_tools.get(fname)
        if not func:
            tool_output = {"error": f"Unknown tool '{fname}'"}
        else:
            try:
                if fname == "dataset_load" or fname == "get_prevalence_by_food" or fname == "get_concentration_stats" or fname == "get_food_sources_for_pathogen":
                    tool_output =  asyncio.run(func(question))

                elif fname == "trend_analysis":
                    if isinstance(fargs, dict):
                        question_arg = question
                        start_year = fargs.get("start_year", 2000)
                        end_year = fargs.get("end_year", datetime.now().year)
                        tool_output = asyncio.run(func(question_arg, start_year, end_year))
                    else:
                        tool_output = {"error": f"Invalid arguments for 'trend_analysis': {fargs}"}

                elif fname == "dataset_summary":
                    tool_output = asyncio.run(func(dataset, collection_name))

                elif fname == "dataset_list_columns":
                    tool_output = func(dataset)

                elif fname in ["dataset_column_description", "dataset_unique_values", "dataset_records_by_group"]:
                    if isinstance(fargs, dict) and "column_name" in fargs:
                        tool_output = func(dataset, fargs["column_name"])
                    else:
                        tool_output = {"error": f"Missing or invalid 'column_name' argument for '{fname}'"}
                
                elif fname == "fallback":
                    tool_output = func()

                else:
                    tool_output = func(dataset)

            except Exception as e:
                tool_output = {"error": f"Tool call failed for '{fname}': {str(e)}"}

        return {
            "tool_output": tool_output,
            "tool_call": tool_call
        }

    # ---------------- Tool registry & schema ----------------
    def _build_tools_registry(self):
        return {
            "dataset_load": dataset_load,
            "dataset_list_columns": dataset_list_columns,
            "dataset_column_description": dataset_column_description,
            "dataset_summary": dataset_summary,
            "dataset_unique_values": dataset_unique_values,
            "dataset_records_by_group": dataset_records_by_group,
            "get_prevalence_by_food": get_prevalence_by_food,
            "get_concentration_stats": get_concentration_stats,
            "get_food_sources_for_pathogen": get_food_sources_for_pathogen,
            "trend_analysis": trend_analysis,
            "fallback": fallback_tool_response,
        }

    def _build_tools_schema(self):
        def schema(name, desc, props=None, required=None):
            return {
                "type": "function",
                "function": {
                    "name": name,
                    "description": desc,
                    "parameters": {
                        "type": "object",
                        "properties": props or {},
                        **({"required": required} if required else {})
                    }
                }
            }
        return [
            schema(
                "dataset_load",
                "Loads the entire, unfiltered dataset from the database. Use this function ONLY for general requests to see the raw data, such as 'load data on Salmonella' or 'show me the whole dataset of Salmonella in Portugal'. Do NOT use this for specific analytical questions about associations, prevalence, or rankings. For those questions, choose a more specific analysis function."
            ),
            schema(
                "dataset_list_columns", 
                "Lists all available column names (fields) found across the entire selected dataset. Useful for discovering what data is available. Use this to answer questions like 'What columns are in the data?' or 'List all fields available in the dataset'.",
                {"column_name": {"type": "string"}},
                ["column_name"]
            ),
            schema(
                "dataset_column_description",
                "Provides a detailed description for a specified column name plus whether it exists in the current dataset and sample values. Use this to answer questions like 'What does the CountryOrigin column represent?' or 'Describe the TempRetail field'.",
                {"column_name": {"type": "string"}},
                ["column_name"]
            ),
            schema(
                "dataset_summary",
                "Provides a global overview of the dataset, including total record count and lists of unique agents, sampling countries, and food categories. Use this to answer questions like 'Give me a summary of the data'."
            ),
            schema(
                "dataset_unique_values",
                "Retrieves a list of all unique, non-null values from a specified column (e.g., 'Category', 'Agent'). Use this to answer questions like 'List unique values of PackStatus in the data' or 'List all Agent found in the data'.",
                {"column_name": {"type": "string"}},
                ["column_name"]
            ),
            schema(
                "dataset_records_by_group",
                "Calculates the number of records for each unique value in a specified column. Returns a dictionary mapping each value to its count. Use for questions like 'how many records for each Category?'.",
                {"column_name": {"type": "string"}},
                ["column_name"]
            ),
            schema(
                "get_prevalence_by_food",
                "Retrieves prevalence statistics for a specified pathogen in a given context (e.g., food category). Use this to answer questions like 'What is the prevalence of Salmonella in dairy products in Italy?' or 'Show me prevalence data for Listeria in ready-to-eat foods'."
            ),
            schema(
                "get_concentration_stats",
                "Retrieves mean concentration, standard deviation, and unit for a pathogen in a specified food category. Use this to answer questions like 'What is the average concentration of E. coli in leafy greens?' or 'Show me concentration stats for Staphylococcus in composite dish in Turkey'."
            ),
            schema(
                "get_food_sources_for_pathogen",
                "Identifies, ranks, and lists the food categories most investigated with a specific pathogen (e.g., 'Norovirus', 'Listeria'). Use this to answer questions like 'Which foods are most investigated with...?', 'What are the top food sources for...?', or 'Find foods linked to a pathogen'."
            ),
            schema(
                "trend_analysis",
                "Analyzes changes in pathogen prevalence over time based on sampling periods. Returns line plot data points with confidence intervals and trends. Use this to answer questions like 'How has the prevalence of Salmonella in poultry changed over the years?' or 'Has Hepatovirus A prevalence in molluscs increased from 2010 to 2025?'.",
                {
                    "question": {"type": "string", "description": "The user's original question."},
                    "start_year": {"type": "integer", "description": "Start year for the trend analysis."},
                    "end_year": {"type": "integer", "description": "End year for the trend analysis."}
                },
                ["question", "start_year", "end_year"]
            ),
            schema(
                "fallback",
                "Provides a polite message indicating that the user's question cannot be answered with the available tools or the user question is out of Pathogens in Foods questions scope. Use this when no other tool is appropriate."
            ),
        ]

    # ---------------- LLM & parsing helpers ----------------
    def _call_llm(self, messages: List[Dict[str, Any]], include_tools: bool) -> Dict[str, Any]:
        payload = {"model": self.model, "messages": messages, "stream": False, "temperature": 0.0, "top_p": 0.1}
        if include_tools:
            payload["tools"] = self.tools_schema
        try:
            resp = requests.post(self.ollama_api_url, json=payload, timeout=120)
            resp.raise_for_status()
            # save_log(f"LLM response: {resp.text}")
            return resp.json()
        except requests.RequestException as e:
            # Handle request exceptions
            save_log(f"LLM request failed: {e}")
            return {"error": str(e)}

    def _split_reasoning(self, content: str) -> Tuple[Optional[str], str]:
        if not content:
            return None, ""
        m = re.search(r"<think>(.*?)</think>", content, flags=re.DOTALL)
        if m:
            return m.group(1).strip(), (content[:m.start()] + content[m.end():]).strip()
        if content.strip().startswith("</think>"):
            return None, content.replace("</think>", "", 1).strip()
        return None, content

    def _extract_original_tool_call_json(self, remainder: str) -> Tuple[Optional[Dict[str, Any]], Optional[str]]:
        snippets = self._extract_json_objects(remainder)
        for s in snippets:
            obj = self._try_json(s)
            if isinstance(obj, dict) and "name" in obj:
                if "arguments" in obj and "parameters" not in obj:
                    obj["parameters"] = obj["arguments"]
                return obj, s
        return None, None

    def _extract_json_objects(self, text: str) -> List[str]:
        objs = []
        stack = []
        start = None
        for i, ch in enumerate(text):
            if ch == '{':
                if not stack:
                    start = i
                stack.append(ch)
            elif ch == '}':
                if stack:
                    stack.pop()
                    if not stack and start is not None:
                        objs.append(text[start:i+1])
                        start = None
        return objs

    def _try_json(self, snippet: str) -> Optional[Dict[str, Any]]:
        try:
            return json.loads(snippet)
        except Exception:
            return None

    def _normalize_tool_call(self, call: Dict[str, Any]) -> Tuple[str, Dict[str, Any]]:
        if "function" in call:
            fn = call["function"]
            fname = fn.get("name")
            args = fn.get("arguments") or fn.get("parameters") or {}
        else:
            fname = call.get("name")
            args = call.get("arguments") or call.get("parameters") or {}
        if isinstance(args, str):
            try:
                args = json.loads(args)
            except Exception:
                args = {}
        return fname, args