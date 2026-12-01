package core

import (
	"strings"
	"testing"
	"time"

	"github.com/metacubex/mihomo/constant"
)

func TestNotificationRouteMissingAndSafeLabels(t *testing.T) {
	if route := readNotificationRoute("HK 02", nil); route.Kind != "unknown" || route.Group != "HK 02" || route.Node != "" {
		t.Fatalf("missing route: %+v", route)
	}
	if label := notificationLabel(" HK 02\n"); label != "HK 02" {
		t.Fatalf("short name changed: %q", label)
	}
	if label := notificationLabel("https://example.test/private-token"); label != "" {
		t.Fatal("URL label exposed")
	}
	if label := notificationLabel(strings.Repeat("港", 120)); len([]rune(label)) != 100 {
		t.Fatal("long Unicode label was not clipped on a rune boundary")
	}
}

func TestNotificationDelayRejectsStaleOrFailedSamples(t *testing.T) {
	now := time.Now()
	history := []constant.DelayHistory{
		{Time: now.Add(-time.Minute), Delay: 64},
		{Time: now, Delay: 99},
	}
	if got := notificationDelay(history, now); got != 99 {
		t.Fatalf("wanted the latest measured delay, got %d", got)
	}
	if got := notificationDelay(history, now.Add(15*time.Minute)); got != 0 {
		t.Fatalf("stale delay leaked: %d", got)
	}
	history[1].Delay = 0
	if got := notificationDelay(history, now); got != 0 {
		t.Fatalf("a newer failure must not reuse an older success: %d", got)
	}
}
