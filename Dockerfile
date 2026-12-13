FROM node:22-alpine AS ui
WORKDIR /ui
COPY frontend/ ./
RUN npm install --no-audit --no-fund && npm run build
COPY assets/FamilyRx-brand-reference.png dist/brand.png

FROM python:3.12-slim
ENV PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1 FAMILYRX_DATA=/data/database
WORKDIR /app
COPY backend/requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt && useradd --uid 10001 --no-create-home familyrx && mkdir /data && chown familyrx /data
COPY backend/ ./
COPY --from=ui /ui/dist ./static
USER 10001:10001
EXPOSE 8080
HEALTHCHECK --interval=20s --timeout=4s --start-period=20s CMD python -c "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8080/api/v1/health',timeout=3)"
CMD ["uvicorn","app:app","--host","0.0.0.0","--port","8080","--no-access-log","--no-proxy-headers"]
