FROM node:22-bookworm-slim

WORKDIR /app

# Create non-root storage dir with write permissions
COPY package*.json ./
RUN npm ci

COPY tsconfig.json ./
COPY src ./src
COPY migrations ./migrations

RUN npm run build

# Pre-create storage directory for authorized local audio
RUN mkdir -p /app/storage/audio

ENV NODE_ENV=production
ENV PORT=3000
EXPOSE 3000

CMD ["npm", "run", "start:prod"]
