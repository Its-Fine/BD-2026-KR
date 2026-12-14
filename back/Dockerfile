FROM node:26-bookworm-slim
WORKDIR /app/back
COPY package.json package-lock.json ./
RUN npm ci --omit=dev --no-audit --no-fund && npm cache clean --force
COPY src ./src
COPY setup.js ./
ENV NODE_ENV=production
USER node
EXPOSE 3000
CMD ["node", "src/server.js"]
