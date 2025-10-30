import chromadb
from datetime import datetime
import os
from .embedding import get_embedding

_current_file_dir = os.path.dirname(os.path.abspath(__file__))
_backend_dir = os.path.join(_current_file_dir, '..')
DB_PATH = os.path.join(_backend_dir, 'databases', 'chroma_db')
LOG_PATH = os.path.join(_backend_dir, 'logs', 'api.log')

def save_log(message):
    with open(LOG_PATH, "a") as f:
        f.write(f"\n\n=========================== [{datetime.now()}]\n\n {message} ===========================\n\n")

save_log(f"Connecting to ChromaDB using absolute path: {DB_PATH}")
# Initialize ChromaDB client with the robust, absolute path
chroma_client = chromadb.PersistentClient(path=DB_PATH)

# Get or create collections
pathogen_schema_collection = chroma_client.get_or_create_collection(name="pathogen_schema")
agent_schema_collection = chroma_client.get_or_create_collection(name="agent_schema")
food_category_collection = chroma_client.get_or_create_collection(name="food_category_schema")
food_subcategory_collection = chroma_client.get_or_create_collection(name="food_subcategory_schema")
food_class_collection = chroma_client.get_or_create_collection(name="food_class_schema")
food_subclass_collection = chroma_client.get_or_create_collection(name="food_subclass_schema")
organ_sampled_collection = chroma_client.get_or_create_collection(name="organ_sampled_schema")
food_class_specie_collection = chroma_client.get_or_create_collection(name="food_class_specie_schema")
food_characteristics_collection = chroma_client.get_or_create_collection(name="food_characteristics_schema")
food_cheese_process_type_collection = chroma_client.get_or_create_collection(name="food_cheese_process_type_schema")
country_collection = chroma_client.get_or_create_collection(name="country_schema")

def find_top_match_for_entity(entity_text: str, collection, top_k=1):
    """
    Finds the best matches for a SINGLE entity string in a ChromaDB collection.
    """
    if not entity_text or not isinstance(entity_text, str):
        return [] # Return empty list if input is invalid

    top_matches = []
    try:
        query_embedding = get_embedding(entity_text)
        results = collection.query(
            query_embeddings=[query_embedding],
            n_results=top_k
        )
        # Check if results are valid and not empty
        if results and results.get("ids") and results["ids"][0]:
            # Loop safely up to n_results or top_k
            num_results = len(results["ids"][0])
            for i in range(num_results):
                match_data = {
                    "id": results["ids"][0][i],
                    "metadata": results["metadatas"][0][i],
                    "document": results["documents"][0][i],
                    "distance": results["distances"][0][i]
                }
                top_matches.append(match_data)
    except Exception as e:
        save_log(f"Error querying ChromaDB for entity '{entity_text}': {e}")

    return top_matches

# Special handling for food items - search across multiple collections and return the best match
def find_best_food_match(entity_text: str, top_k=1):
    """
    Searches across multiple food collections and returns the match with the smallest distance.
    
    Args:
        entity_text (str): The food item text to search for
        top_k (int): Number of results to return from each collection before finding the best
    
    Returns:
        list: A list containing the single best match, or empty list if no matches found
    """
    if not entity_text or not isinstance(entity_text, str):
        return []

    # List of all food-related collections to search
    food_collections = [
        food_category_collection,
        food_subcategory_collection, 
        food_class_collection,
        food_subclass_collection,
        food_cheese_process_type_collection
    ]
    
    all_candidates = []
    
    # Search each collection and collect all candidates
    for collection in food_collections:
        try:
            matches = find_top_match_for_entity(entity_text, collection, top_k)
            all_candidates.extend(matches)
        except Exception as e:
            save_log(f"Error searching food collection for '{entity_text}': {e}")
            continue
    
    # If no matches found, return empty list
    if not all_candidates:
        return []
    
    # save_log(f"Found {len(all_candidates)} candidates for '{entity_text}' across food collections.")
    # save_log(f"Candidates: {all_candidates}")
    
    # Sort all candidates by distance (ascending) and return the best one
    best_match = min(all_candidates, key=lambda x: x['distance'])
    return [best_match]  # Return as list to maintain consistency with other functions

# Main function to match entities to their respective schema collections
def match_entities_to_schema(entities):
    def get_matches(key):
        # Set k=1 for query matching
        current_k = 1

        entity_value = entities.get(key)
        if entity_value:
            # Special handling for food_item - search across multiple collections
            if key == "food_item":
                if isinstance(entity_value, list):
                    all_matches = []
                    for item in entity_value:
                        all_matches.extend(find_best_food_match(item, current_k))
                    return all_matches
                else:  # It's a string
                    return find_best_food_match(entity_value, current_k)
            
            # Standard handling for other entities
            else:
                if isinstance(entity_value, list):
                    all_matches = []
                    for item in entity_value:
                        all_matches.extend(find_top_match_for_entity(item, collection_map[key], current_k))
                    return all_matches
                else:  # It's a string
                    return find_top_match_for_entity(entity_value, collection_map[key], current_k)
        return None

    # Map keys to their respective collections (food_item is handled separately)
    collection_map = {
        "pathogen": pathogen_schema_collection,
        "agent": agent_schema_collection,
        "food_item": None,  # Not used due to special handling
        "sampling_stage": food_characteristics_collection,
        "temperature_retail": food_characteristics_collection,
        "rte_status": food_characteristics_collection,
        "organ_of_sampling": organ_sampled_collection,
        "food_state": food_characteristics_collection,
        "country_sampling": country_collection
    }

    # Process all entities using the helper function
    matched_results = {key: get_matches(key) for key in collection_map.keys()}

    save_log(f"Matched results: {matched_results}")

    return {
        "pathogen": matched_results.get("pathogen"),
        "agent": matched_results.get("agent"),
        "food_item": matched_results.get("food_item"),
        "sampling_stage": matched_results.get("sampling_stage"),
        "temperature_retail": matched_results.get("temperature_retail"),
        "rte_status": matched_results.get("rte_status"),
        "organ_of_sampling": matched_results.get("organ_of_sampling"),
        "food_state": matched_results.get("food_state"),
        "country_sampling": matched_results.get("country_sampling")
    }