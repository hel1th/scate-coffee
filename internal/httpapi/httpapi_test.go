package httpapi

import (
	"context"
	"errors"
	"net/http"
	"testing"
)

func TestHealthAndReadiness(t *testing.T) {
	var dbErr error
	handler := New(nil, nil, nil, nil, func(context.Context) error { return dbErr })

	apiRequest(t, handler, "GET", "/ready", "", http.StatusOK, "")
	dbErr = errors.New("database offline")
	apiRequest(t, handler, "GET", "/ready", "", http.StatusServiceUnavailable, "database_unavailable")
	apiRequest(t, handler, "GET", "/health", "", http.StatusOK, "")
}
