FROM node:24-bookworm-slim AS base
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates openssl \
    && rm -rf /var/lib/apt/lists/*
WORKDIR /app
ENV NEXT_TELEMETRY_DISABLED=1

FROM base AS build
# Prisma loads this URL during generation. There is no database in the build.
ENV DATABASE_MIGRATION_URL=postgresql://build@127.0.0.1:5432/build
COPY . .
RUN npm ci --no-audit --no-fund
RUN npm run build && test -s .next/BUILD_ID && rm -rf .next/cache node_modules/.cache

FROM base AS runtime
ENV NODE_ENV=production PORT=3001
# Keep tsx, Prisma CLI, raw TS modules and the generated client for operational commands.
COPY --from=build --chown=node:node /app/ ./
USER node
EXPOSE 3001
CMD ["node", "node_modules/next/dist/bin/next", "start", "-H", "0.0.0.0", "-p", "3001"]
