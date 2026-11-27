package core

import (
	"context"
	"fmt"
	"io"
	"net/url"
	"time"

	"github.com/metacubex/mihomo/component/ca"
	"github.com/metacubex/mihomo/component/dialer"
	mihomoHttp "github.com/metacubex/mihomo/component/http"
)

const maxHostModuleBytes = 4 << 20

func handleFetchHostModuleDirect(params HostModuleFetchParams) (string, error) {
	target, err := url.Parse(params.URL)
	if err != nil || target.Host == "" || (target.Scheme != "https" && target.Scheme != "http") {
		return "", fmt.Errorf("invalid Hosts module URL")
	}
	ctx, cancel := context.WithTimeout(context.Background(), 20*time.Second)
	defer cancel()
	headers := make(map[string][]string, len(params.Headers))
	for name, value := range params.Headers {
		headers[name] = []string{value}
	}
	response, err := mihomoHttp.HttpRequest(ctx, params.URL, "GET", headers, nil,
		mihomoHttp.WithDialer(dialer.NewDialer()),
		mihomoHttp.WithCAOption(ca.Option{ZeroTrust: true}))
	if err != nil {
		return "", err
	}
	defer response.Body.Close()
	if response.StatusCode < 200 || response.StatusCode >= 300 {
		return "", fmt.Errorf("Hosts module HTTP status %d", response.StatusCode)
	}
	body, err := io.ReadAll(io.LimitReader(response.Body, maxHostModuleBytes+1))
	if err != nil {
		return "", err
	}
	if len(body) > maxHostModuleBytes {
		return "", fmt.Errorf("Hosts module exceeds 4 MiB")
	}
	return string(body), nil
}
