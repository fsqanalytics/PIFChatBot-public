from pymongo import MongoClient
from bson.objectid import ObjectId
from apscheduler.schedulers.blocking import BlockingScheduler
from datetime import datetime
import json
import os
from release_data_dates import get_filter_max_date

# MongoDB connection setup
client = MongoClient("mongodb://localhost:27017/")
db = client["pif_database"]

def fetch_object_by_id(collection, object_id):
    try:
        # Convert the string ID to ObjectId
        obj_id = ObjectId(object_id)
        result = db[collection].find_one({"_id": obj_id})
        if result:
            return result
        else:
            print(f"No object found with ID: {object_id}")
            return None
    except Exception as e:
        print(f"Error fetching object by ID: {e}")
        return None
    

def build_smart_trees():
    # Fetch the object from the database
    pathogens_obj = fetch_object_by_id("chatbot", "Itentionally omitted")
    food_obj = fetch_object_by_id("food_struct", "Itentionally omitted")
    max_date = get_filter_max_date()
    # create log file
    # log_file = "build_smart_trees.log"
        
    

    if not pathogens_obj or not food_obj:
        print("Failed to fetch necessary objects from the database.")
        return
    
    # remove the "_id" field from the fetched objects
    del pathogens_obj["_id"]
    del food_obj["_id"]
    pathogen_node = {"name": "Pathogens", "children": []}
    
    # constraint for 'all' for the food categories
    excluded_food_categories = ["Meat and meat products", "Milk and milk products (dairy)", "Composite dishes", "Aquatic based food"]

    for pathogen in pathogens_obj.keys():
        
        collection = db[pathogen]
        pathogen_node["children"].append({"name": pathogen.capitalize()})
        agent_node = {"name": pathogen.capitalize(), "children": []}
        
        for agent in pathogens_obj[pathogen]:

            food_category_node = {"name": "Food Categories", "children": []}
            agent_node["children"].append({"name": agent})
            
            for food_category in food_obj.keys():
                
                food_subcategory_node = {"name": food_category, "children": []}

                for food_subcategory in food_obj[food_category]:

                    query = {
                        "Agent": agent,
                        "Category": food_category,
                        "SubCategory": food_subcategory,
                        "InsertionDate": {"$lte": max_date}
                    }
                    
                    count = collection.count_documents(query)
                    
                    
                    if count > 3:
                        # add query and count to log file
                        # with open(log_file, "a") as f:
                            # f.write(f"Query: {query}\n")
                            # f.write(f"Count: {count}\n")

                        # add the food subcategory to the food category node
                        food_subcategory_node["children"].append({"name": food_subcategory})
                        
                        # add the food category to the food category node
                        # check if food category already exists
                        food_category_exists = False
                        for child in food_category_node["children"]:
                            if child["name"] == food_category:
                                food_category_exists = True
                                break
                        
                        # if food category does not exist, add it
                        if not food_category_exists:
                            food_category_node["children"].append({"name": food_category})
                
                formatted_agent = lowercase_and_remove_spaces(agent)
                formatted_food_category = lowercase_and_remove_spaces(food_category)
                # check if the food subcategory node has children
                if food_subcategory_node["children"]:
                    # add All to the food subcategory node
                    if not pathogen == 'bacteria' or food_category not in excluded_food_categories:
                        food_subcategory_node["children"].append({"name": "All"})
                    with open(f"output/{pathogen}_{formatted_agent}_{formatted_food_category}.json", "w") as f:
                        json.dump(food_subcategory_node, f, indent=4)
            
            formatted_agent = lowercase_and_remove_spaces(agent)
            # check if the food category node has children
            if food_category_node["children"]:
                with open(f"output/{pathogen}_{formatted_agent}_food_categories.json", "w") as f:
                    json.dump(food_category_node, f, indent=4)
        
        with open(f"output/pathogen_{pathogen}_tree.json", "w") as f:
            json.dump(agent_node, f, indent=4)
    
    with open("output/pathogen_tree_categories.json", "w") as f:
        json.dump(pathogen_node, f, indent=4)
            
            
# function to copy the output files to the frontend/public/data directory
def copy_output_files():
    output_dir = "output"
    static_dir = "../frontend/public/data"
    if os.path.exists(output_dir):
        for filename in os.listdir(output_dir):
            file_path = os.path.join(output_dir, filename)
            try:
                if os.path.isfile(file_path):
                    # copy the file to the static directory
                    static_file_path = os.path.join(static_dir, filename)
                    with open(file_path, "r") as f:
                        data = f.read()
                    with open(static_file_path, "w") as f:
                        f.write(data)
            except Exception as e:
                print(f"Error copying file {file_path} to {static_file_path}: {e}")
            
            
def clean_output_directory():
    # delete all files in the output directory
    output_dir = "output"
    if os.path.exists(output_dir):
        for filename in os.listdir(output_dir):
            file_path = os.path.join(output_dir, filename)
            try:
                if os.path.isfile(file_path):
                    os.unlink(file_path)
            except Exception as e:
                print(f"Error deleting file {file_path}: {e}")
    else:
        print(f"Output directory {output_dir} does not exist.")
        # create the output directory if it does not exist
        os.makedirs(output_dir)
        print(f"Output directory {output_dir} created.")
        

def clean_public_data_directory():
    # delete all files in the public data directory
    static_dir = "../frontend/public/data"
    if os.path.exists(static_dir):
        for filename in os.listdir(static_dir):
            file_path = os.path.join(static_dir, filename)
            try:
                if os.path.isfile(file_path):
                    os.unlink(file_path)
            except Exception as e:
                print(f"Error deleting file {file_path}: {e}")
    else:
        print(f"Static directory {static_dir} does not exist.")
        # create the static directory if it does not exist
        os.makedirs(static_dir)
        print(f"Static directory {static_dir} created.")
        
# Helper functions to lowercase and remove spaces from strings
def lowercase_and_remove_spaces(string):
    return string.lower().replace(" ", "_")
    
    
clean_output_directory()    
build_smart_trees()
clean_public_data_directory()
copy_output_files()