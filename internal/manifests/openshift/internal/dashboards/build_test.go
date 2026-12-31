package dashboards

import (
	"encoding/json"
	"testing"

	"github.com/stretchr/testify/require"
)

const (
	lokiStackChunkDashboardFile      = "grafana-dashboard-lokistack-chunks.json"
	lokiStackReadsDashboardFile      = "grafana-dashboard-lokistack-reads.json"
	lokiStackWritesDashboardFile     = "grafana-dashboard-lokistack-writes.json"
	lokiStackRetentionDashboardFile  = "grafana-dashboard-lokistack-retention.json"
	lokiStackQueryUsageDashboardFile = "grafana-dashboard-lokistack-query-usage.json"
)

func TestContent(t *testing.T) {
	m, r := Content()
	require.Len(t, m, 5)
	require.Equal(t, dashboardMap, m)
	require.Equal(t, dashboardRules, r)

	require.Contains(t, m, lokiStackChunkDashboardFile)
	require.Contains(t, m, lokiStackReadsDashboardFile)
	require.Contains(t, m, lokiStackWritesDashboardFile)
	require.Contains(t, m, lokiStackRetentionDashboardFile)
	require.Contains(t, m, lokiStackQueryUsageDashboardFile)
	require.NotContains(t, m, lokiStackDashboardRulesFile)
}

func TestQueryUsageDashboard(t *testing.T) {
	m, _ := Content()
	raw := m[lokiStackQueryUsageDashboardFile]

	var dash struct {
		Title string `json:"title"`
		UID   string `json:"uid"`
	}
	require.NoError(t, json.Unmarshal(raw, &dash))
	require.Equal(t, "OpenShift Logging / LokiStack / Query usage", dash.Title)
	require.Equal(t, "lokistack-query-usage", dash.UID)
	require.Contains(t, string(raw), "loki_query_seconds_total")
	require.Contains(t, string(raw), "loki_query_fetched_chunks_bytes_total")
	require.Contains(t, string(raw), "loki_query_fetched_series_total")
	require.Contains(t, string(raw), "loki_logql_querystats_bytes_processed_total")
	require.Contains(t, string(raw), "loki_logql_querystats_latency_seconds_bucket")
}
