FROM python:3.13-slim
WORKDIR /app
RUN python -m pip install --only-binary=:all: --no-cache-dir 'aiortc==1.17.2' 'aiohttp>=3.13.4,<4' 'Pillow>=12.2,<14'
COPY doorbell.py /app/
USER 1000:1000
CMD ["python","-I","-B","/app/doorbell.py"]
