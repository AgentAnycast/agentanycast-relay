FROM node:22-alpine AS web
WORKDIR /web
COPY agentanycast-relay/web/package.json agentanycast-relay/web/package-lock.json ./
RUN npm ci
COPY agentanycast-relay/web/src/ src/
COPY agentanycast-relay/web/esbuild.config.js ./
RUN npm run build && cp src/index.html dist/

# Build context is the parent directory containing all repos.
# Generate agentanycast/proto/gen/go with buf.gen.go.yaml first.
FROM golang:1.25-alpine AS builder

RUN apk add --no-cache git

WORKDIR /src

# Copy proto dependency first.
COPY agentanycast/proto/go.mod agentanycast/proto/go.sum /src/agentanycast/proto/
COPY agentanycast/proto/gen/go/ /src/agentanycast/proto/gen/go/

# Copy relay source and download deps.
COPY agentanycast-relay/go.mod agentanycast-relay/go.sum /src/agentanycast-relay/
WORKDIR /src/agentanycast-relay
RUN go mod download

COPY agentanycast-relay/ /src/agentanycast-relay/
COPY --from=web /web/dist/ internal/api/web/
RUN CGO_ENABLED=0 go build -trimpath -ldflags="-s -w" -o /relay ./cmd/relay

# Runtime stage
FROM alpine:3.20

RUN apk add --no-cache ca-certificates \
    && addgroup -S agentanycast && adduser -S agentanycast -G agentanycast \
    && mkdir -m 0700 /data && chown agentanycast:agentanycast /data

COPY --from=builder /relay /usr/local/bin/agentanycast-relay

USER agentanycast

EXPOSE 4001/tcp
EXPOSE 4001/udp
EXPOSE 8080/tcp

ENTRYPOINT ["/usr/local/bin/agentanycast-relay"]
CMD ["--listen", "/ip4/0.0.0.0/tcp/4001", "--mcp-listen", ":8080"]
