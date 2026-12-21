FROM python:3.12-slim

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1

WORKDIR /app

COPY app/requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY app/manage.py .
COPY app/docker_project/ docker_project/

EXPOSE 8000

ENV HOME=/tmp
USER 10001
CMD ["gunicorn", "--bind", "0.0.0.0:8000", "docker_project.wsgi:application"]
