FROM golang:1.26-alpine AS build
WORKDIR /src
COPY go.mod go.sum ./
RUN go mod download
COPY cmd ./cmd
COPY internal ./internal
RUN CGO_ENABLED=0 go build -trimpath -o /out/coffee-api ./cmd/api

FROM alpine:3.23
COPY --from=build /out/coffee-api /usr/local/bin/coffee-api
USER 65534:65534
EXPOSE 8080
ENTRYPOINT ["/usr/local/bin/coffee-api"]
