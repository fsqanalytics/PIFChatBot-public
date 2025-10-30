from app import app

if __name__ == "__main__":
    # Development server only. For production, run behind a WSGI/ASGI server
    # (e.g., gunicorn/uvicorn) and a reverse proxy.
    app.run(
        debug=True,
        host="0.0.0.0",
        port=5000
    )