FROM golang:1.26.12-alpine AS build

WORKDIR /src
COPY go.mod go.sum ./
RUN go mod download

COPY . .
RUN CGO_ENABLED=0 GOOS=linux GOARCH=amd64 go build -trimpath -ldflags="-s -w" -o /out/tasksd ./cmd/tasksd

FROM gcr.io/distroless/static-debian12:nonroot

ENV GOMEMLIMIT=40MiB \
    LISTEN_ADDR=:8080 \
    DATABASE_PATH=/data/tasks.db

COPY --from=build /out/tasksd /tasksd

EXPOSE 8080
USER nonroot:nonroot
ENTRYPOINT ["/tasksd"]
