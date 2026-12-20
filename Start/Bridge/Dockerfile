FROM node:22-slim
WORKDIR /app
COPY package*.json ./
RUN npm ci --ignore-scripts --no-audit --no-fund && npm cache clean --force
COPY *.mjs menu.json ./
COPY play/ ./play/
USER node
CMD ["node","server.mjs"]
