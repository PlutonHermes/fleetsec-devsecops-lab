FROM python:3.13.1-alpine3.21

WORKDIR /app
RUN apk update && apk upgrade --no-cache && adduser -D -s /bin/sh appuser

COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY app/ ./app/
USER appuser

EXPOSE 8000
CMD ["uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000"]
