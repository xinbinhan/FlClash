package core

import (
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
)

func TestFetchHostModuleDirect(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.Header.Get("Authorization") != "Bearer sample" {
			w.WriteHeader(401)
			return
		}
		_, _ = w.Write([]byte("[Host]\nentry.example = 192.0.2.1"))
	}))
	defer server.Close()
	body, err := handleFetchHostModuleDirect(HostModuleFetchParams{
		URL: server.URL, Headers: map[string]string{"Authorization": "Bearer sample"},
	})
	if err != nil || !strings.Contains(body, "192.0.2.1") {
		t.Fatalf("body=%q err=%v", body, err)
	}
}

func TestFetchHostModuleRejectsHTTPFailure(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) { w.WriteHeader(503) }))
	defer server.Close()
	if _, err := handleFetchHostModuleDirect(HostModuleFetchParams{URL: server.URL}); err == nil {
		t.Fatal("wanted HTTP error")
	}
}

func TestFetchHostModuleRejectsOversizeBody(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
		_, _ = w.Write([]byte(strings.Repeat("x", maxHostModuleBytes+1)))
	}))
	defer server.Close()
	if _, err := handleFetchHostModuleDirect(HostModuleFetchParams{URL: server.URL}); err == nil {
		t.Fatal("wanted size error")
	}
}

func TestFetchHostModuleRejectsUntrustedTLS(t *testing.T) {
	withSkipCertVerify(t, true)
	server := httptest.NewTLSServer(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) { _, _ = w.Write([]byte("[Host]")) }))
	defer server.Close()
	if _, err := handleFetchHostModuleDirect(HostModuleFetchParams{URL: server.URL}); err == nil {
		t.Fatal("wanted TLS error even with the general bypass enabled")
	}
}

func TestFetchHostModuleRejectsOtherSchemes(t *testing.T) {
	for _, target := range []string{"file:///tmp/module", "ftp://example.com/module", "https:///module", "://"} {
		if _, err := handleFetchHostModuleDirect(HostModuleFetchParams{URL: target}); err == nil {
			t.Fatalf("accepted %q", target)
		}
	}
}
