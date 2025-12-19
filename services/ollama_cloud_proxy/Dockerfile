# Start with an official Python runtime as a parent image
FROM python:3.11-slim

# Set the working directory in the container
WORKDIR /app

# Copy the requirements file into the container at /app
COPY ./requirements.txt /app/requirements.txt

# Install any needed packages specified in requirements.txt
RUN pip install --no-cache-dir --upgrade pip && \
    pip install --no-cache-dir -r /app/requirements.txt

# Copy the rest of the application code into the container at /app
# This includes your 'app' directory and '.env.example' (though .env itself should be managed via docker-compose)
COPY ./app /app/app
COPY ./.env.example /app/.env.example
# Files are now relative to the Dockerfile location in services/ollama_cloud_proxy

# Make port 11435 available to the world outside this container
# (We'll map this in docker-compose.yml)
# The port number should match what uvicorn will run on INSIDE the container.
# The app/main.py uses 11435 if run directly, so we'll stick to that for consistency.
EXPOSE 11435

# Define environment variable for the Python path (if needed, though often not for simple structures)
# ENV PYTHONPATH=/app

# Run app.main.py when the container launches
# We use 0.0.0.0 to bind to all interfaces within the container.
# The port should match the EXPOSE instruction and what app/main.py expects.
CMD ["uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "11435"]
