package main

import (
	"fmt"
	"log"
	"net/http"
	"os"
	"strconv"
	"sync/atomic"
	"time"
)

var requests atomic.Uint64

func env(name, fallback string) string {
	if value := os.Getenv(name); value != "" {
		return value
	}
	return fallback
}

func main() {
	version := env("APP_VERSION", "unknown")
	rollout := env("ROLLOUT_NAME", "unknown")
	pod := env("POD_NAME", "unknown")
	color := env("APP_COLOR", version)

	http.HandleFunc("/", func(w http.ResponseWriter, r *http.Request) {
		count := requests.Add(1)
		w.Header().Set("Content-Type", "application/json")
		w.Header().Set("Cache-Control", "no-store")
		fmt.Fprintf(w, `{"rollout":%q,"version":%q,"color":%q,"pod":%q,"request":%d,"time":%q}`+"\n",
			rollout, version, color, pod, count, time.Now().Format(time.RFC3339Nano))
	})
	http.HandleFunc("/healthz", func(w http.ResponseWriter, _ *http.Request) {
		w.WriteHeader(http.StatusOK)
		fmt.Fprintln(w, "ok")
	})
	http.HandleFunc("/metrics", func(w http.ResponseWriter, _ *http.Request) {
		w.Header().Set("Content-Type", "text/plain; version=0.0.4")
		fmt.Fprintln(w, "# HELP rollout_demo_requests_total HTTP requests handled by this application pod.")
		fmt.Fprintln(w, "# TYPE rollout_demo_requests_total counter")
		fmt.Fprintf(w, "rollout_demo_requests_total{rollout=%s,version=%s,color=%s,pod=%s} %s\n",
			strconv.Quote(rollout), strconv.Quote(version), strconv.Quote(color), strconv.Quote(pod), strconv.FormatUint(requests.Load(), 10))
	})

	log.Printf("rollout-demo listening on :8080 rollout=%s version=%s color=%s pod=%s", rollout, version, color, pod)
	log.Fatal(http.ListenAndServe(":8080", nil))
}
