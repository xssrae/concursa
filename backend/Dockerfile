FROM python:3.12-slim

ENV PYTHONUNBUFFERED=1 \
    RASTREADOR_DB=/dados/editais.db \
    RASTREADOR_CONFIG_DIR=/app/config

WORKDIR /app
COPY pyproject.toml ./
COPY rastreador ./rastreador
RUN pip install --no-cache-dir .
COPY config ./config

RUN useradd --system --uid 10001 rastreador && mkdir /dados && chown rastreador /dados
USER rastreador
VOLUME /dados
EXPOSE 8000

ENTRYPOINT ["python", "-m", "rastreador"]
CMD ["serve", "--host", "0.0.0.0"]
