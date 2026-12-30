# The backend: both doors in one process (backend/README.md, "Run it"). From the repository's root:
#   docker build -f backend/Dockerfile -t wow-backend .
#   docker run --env-file /etc/wow/backend.env -p 10.0.0.2:8080:8080 -p 127.0.0.1:8081:8081 wow-backend
# 8080 is for our game machines, on the private network's address only; 8081 for the HTTPS proxy.
# Nothing secret is in the image: every setting is in the environment (backend/.env.example).
FROM python:3.13-slim
WORKDIR /srv/wow
COPY backend/requirements.txt backend/requirements.txt
RUN pip install --no-cache-dir -r backend/requirements.txt && useradd --system --no-create-home wow
COPY backend/__init__.py backend/__init__.py
COPY backend/app backend/app
COPY backend/db backend/db
# (The living world's people and jobs: the same files the game reads.)
COPY data/life data/life
COPY data/living data/living
USER wow
ENV PYTHONUNBUFFERED=1 WOW_SERVICE_BIND=0.0.0.0:8080 WOW_FRONT_BIND=0.0.0.0:8081
EXPOSE 8080 8081
HEALTHCHECK --interval=15s --timeout=4s --start-period=10s CMD ["python", "-c", "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8080/v1/health', timeout=3)"]
CMD ["python", "-m", "backend.app.serve"]
