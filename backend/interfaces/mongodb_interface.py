import os
from datetime import datetime
from pymongo import MongoClient
from bson import ObjectId

MONGO_URI = "mongodb://localhost:27017"
DB_NAME = "pif_database"

_current_file_dir = os.path.dirname(os.path.abspath(__file__))
_backend_dir = os.path.join(_current_file_dir, '..')
LOG_PATH = os.path.join(_backend_dir, 'logs', 'api.log')

def save_log(message):
    with open(LOG_PATH, "a") as f:
        f.write(f"\n\n=========================== [{datetime.now()}]\n\n {message} ===========================\n\n")

def get_mongo_client():
    return MongoClient(MONGO_URI)


def get_collection(collection_name):
    client = get_mongo_client()
    db = client[DB_NAME]
    return db[collection_name]


# Function to enrich datasets with study data (DurationSurvey and Year)
def enrich_with_study_data(query_results, study_collection):
    enriched = []
    for bac_data in query_results:
        study = study_collection.find_one(
            {"StudyID": bac_data.get("StudyID")},
            {"_id": 0, "DurationSurvey": 1, "Year": 1}
        )
        if study:
            enriched_doc = {**bac_data, **study}
        else:
            enriched_doc = bac_data
        enriched.append(enriched_doc)
    save_log(f"Enriched {len(enriched)} documents with study data.")
    return enriched


# Function to execute MongoDB queries
def execute_mongo_query(mongo_query, collection_name):
    
    if not collection_name:
        save_log(f"Error: Collection name is empty. Cannot execute query: {mongo_query}")
        return []

    save_log(f"Executing MongoDB query on collection '{collection_name}': {mongo_query}")
    
    # Get the actual pymongo collection object
    db_collection = get_collection(collection_name.lower())
    study_collection = get_collection("study")

    if db_collection is None:
        save_log("Error: Database collection object is None. Cannot proceed.")
        return []

    try:
        if isinstance(mongo_query, dict):  # This is a standard find query
            # Adjust query to use $in operator for SubCategory if it is a list
            if 'SubCategory' in mongo_query and isinstance(mongo_query['SubCategory'], list):
                mongo_query['SubCategory'] = {"$in": mongo_query['SubCategory']}
            
            save_log(f"MongoDB find query: {mongo_query}")
            results = list(db_collection.find(mongo_query))
        
        else:
            save_log(f"Error: Query is not a valid list or dict: {mongo_query}")
            return []

        # Convert ObjectId and datetime to string
        for doc in results:
            for key, value in doc.items():
                if isinstance(value, ObjectId):
                    doc[key] = str(value)
                elif isinstance(value, datetime):
                    doc[key] = value.isoformat()

        return enrich_with_study_data(results, study_collection)

    except Exception as e:
        save_log(f"Error executing query: {e}")
        return []