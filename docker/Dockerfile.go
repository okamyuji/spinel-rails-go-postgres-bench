FROM golang:1.27-trixie AS b
WORKDIR /s
COPY go/ .
RUN CGO_ENABLED=0 go build -o /app .
FROM debian:trixie-slim
COPY --from=b /app /app
CMD ["/app"]
