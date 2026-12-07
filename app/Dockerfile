FROM golang:1.23-alpine AS build
WORKDIR /src
COPY go.mod main.go ./
RUN CGO_ENABLED=0 go build -trimpath -ldflags="-s -w" -o /rollout-demo .

FROM scratch
COPY --from=build /rollout-demo /rollout-demo
USER 65532:65532
EXPOSE 8080
ENTRYPOINT ["/rollout-demo"]

