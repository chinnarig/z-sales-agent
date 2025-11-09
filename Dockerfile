FROM python:3.11-slim

# Set environment variables
ENV PYTHONUNBUFFERED=1
WORKDIR /app
ENV PYTHONPATH=/app

# Install dependencies
COPY requirements.txt ./
RUN pip install --no-cache-dir -r requirements.txt

# Copy application source
COPY . .

# Cloud Run expects the app to bind to $PORT
# Explicitly set the port
ENV PORT=8080
EXPOSE ${PORT}

# Set Python to run in unbuffered mode
ENV PYTHONUNBUFFERED=1

# Start the server directly with uvicorn
CMD ["uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8080"]
