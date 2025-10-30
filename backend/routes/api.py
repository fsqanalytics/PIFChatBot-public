import json
from flask import Blueprint, request, jsonify
from interfaces.mongodb_interface import execute_mongo_query
from backend.model.prompt_functions import summarize_dataset
from backend.model.prompt_functions import extract_model_reasoning_response
from backend.model.prompt_functions import summarize_meta_analysis
from backend.model.prompt_functions import generate_report
from backend.model.prompt_functions import save_log
from model.pif_agent import PIFAgent

api_blueprint = Blueprint("api", __name__)

# Instantiate one agent object (stateless usage per request dataset)
_agent = PIFAgent()

def _cors_preflight():
    response = jsonify({"status": "preflight"})
    response.headers.add("Access-Control-Allow-Headers", "Content-Type")
    response.headers.add("Access-Control-Allow-Methods", "POST, OPTIONS")
    response.headers.add("Access-Control-Allow-Origin", "*")
    return response


def _add_cors(resp):
    resp.headers.add("Access-Control-Allow-Origin", "*")
    return resp


def _parse_body():
    if request.data and not request.json:
        try:
            return json.loads(request.data.decode("utf-8"))
        except Exception:
            return {}
    return request.json or {}


@api_blueprint.route("/load-dataset", methods=["POST", "OPTIONS"])
def load_selected_dataset():        
    if request.method == "OPTIONS":
        response = jsonify({"status": "preflight"})
        response.headers.add("Access-Control-Allow-Headers", "Content-Type")
        return response
    
    try:
        # Parse data
        data = request.json
        
        # convert data to dict
        if isinstance(data, str):
            try:
                data = json.loads(data)
            except json.JSONDecodeError:
                return jsonify({"error": "Invalid JSON format"}), 400

        # Execute query
        result = execute_mongo_query(data.get("query"), data.get("collection_name"))
        
        response = jsonify({
            "results": result.to_dict(orient="records") if hasattr(result, "to_dict") else result
        })
        return response
    except Exception as e:
        save_log(f"Error in load_selected_dataset: {str(e)}")
        return jsonify({"error": f"An error occurred: {str(e)}"}), 500


@api_blueprint.route("/descriptive-summary", methods=["POST", "OPTIONS"])
def summarize_dataset_api():        
    if request.method == "OPTIONS":
        response = jsonify({"status": "preflight"})
        response.headers.add("Access-Control-Allow-Headers", "Content-Type")
        return response
    
    try:
        data = request.get_json()

        if not data:
            return jsonify({"error": "No input data provided"}), 400

        descriptive_summary = summarize_dataset(data)
        reasoning, summary = extract_model_reasoning_response(descriptive_summary)

        return jsonify({
            "descriptive_summary": summary,
            "model_reasoning": reasoning
        }), 200

    except Exception as e:
        save_log(f"Error in summarize_dataset_api: {str(e)}")
        return jsonify({"error": f"An error occurred: {str(e)}"}), 500


@api_blueprint.route("/meta-analysis-summary", methods=["POST", "OPTIONS"])
def summarize_meta_analysis_api():
    if request.method == "OPTIONS":
        response = jsonify({"status": "preflight"})
        response.headers.add("Access-Control-Allow-Headers", "Content-Type")
        return response
    
    try:
        data = request.get_json()

        if not data:
            return jsonify({"error": "No input data provided"}), 400

        meta_analysis_summary = summarize_meta_analysis(data)
        reasoning, summary = extract_model_reasoning_response(meta_analysis_summary)

        return jsonify({
            "meta_analysis_summary": summary,
            "model_reasoning": reasoning
        }), 200

    except Exception as e:
        save_log(f"Error in summarize_meta_analysis_api: {str(e)}")
        return jsonify({"error": f"An error occurred: {str(e)}"}), 500

    
@api_blueprint.route("/generate-report", methods=["POST", "OPTIONS"])
def generate_report_api():
    if request.method == "OPTIONS":
        response = jsonify({"status": "preflight"})
        response.headers.add("Access-Control-Allow-Headers", "Content-Type")
        return response
    
    try:
        data = request.get_json()

        if not data:
            return jsonify({"error": "No input data provided"}), 400

        report = generate_report(data)

        return jsonify({
            "report": report
        }), 200

    except Exception as e:
        save_log(f"Error in generate_report_api: {str(e)}")
        return jsonify({"error": f"An error occurred: {str(e)}"}), 500
        

@api_blueprint.route("/qa", methods=["POST", "OPTIONS"])
def qa():
    if request.method == "OPTIONS":
        return _cors_preflight()

    try:
        body = _parse_body()
        question = body.get("question")
        dataset = body.get("dataset")
        collection_name = body.get("collection_name")

        if not isinstance(dataset, list):
            return _add_cors(jsonify({"error": "'dataset' must be a list"})), 400

        response = _agent.run_question(
            question=question,
            dataset=dataset,
            collection_name=collection_name
        )

        return _add_cors(jsonify(response))

    except Exception as e:
        save_log(f"/qa error: {str(e)}")
        return _add_cors(jsonify({"error": str(e)})), 500