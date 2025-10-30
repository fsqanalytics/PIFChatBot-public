from flask import Flask, render_template, send_from_directory

# If you make cross-origin requests during development (e.g., different ports),
# uncomment the following two lines:
# from flask_cors import CORS
# CORS(app)

app = Flask(
    __name__,
    # static_folder="static",
    template_folder="templates"
)

@app.route("/")
def index():
    # Single Page Application entry
    return render_template("index.html")

@app.route("/data/<path:filename>")
def serve_data(filename):
    # Serve precomputed JSONs for smart trees
    return send_from_directory("public/data", filename)
