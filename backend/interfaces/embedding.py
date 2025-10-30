from sentence_transformers import SentenceTransformer

# Load the embedding model globally
embedding_model = SentenceTransformer("all-MiniLM-L6-v2")

def get_embedding(text):
  return embedding_model.encode(text).tolist()