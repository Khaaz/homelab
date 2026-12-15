FROM golang:1.27-alpine3.25 AS builder

WORKDIR /src/minica
COPY ./minica .
RUN CGO_ENABLED=0 go build -o /out/minica .

FROM alpine:3.25

ENV DOMAIN="l.ab"
ENV ROOT_CN="Homelab"

COPY ./scripts /scripts
RUN chmod +x /scripts/entrypoint.sh
COPY --from=builder /out/minica /app/minica/minica

WORKDIR /app/certs

CMD ["sh", "-c", "/scripts/entrypoint.sh"]
