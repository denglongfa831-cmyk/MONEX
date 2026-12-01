package core

import (
	"strings"
	"time"
	"unicode"

	"github.com/metacubex/mihomo/adapter/outboundgroup"
	"github.com/metacubex/mihomo/constant"
)

type notificationRoute struct {
	Kind  string `json:"kind"`
	Group string `json:"group,omitempty"`
	Node  string `json:"node,omitempty"`
	Delay uint16 `json:"delay,omitempty"`
}

func readNotificationRoute(root string, proxies map[string]constant.Proxy) notificationRoute {
	route := notificationRoute{Kind: "unknown", Group: notificationLabel(root)}
	seen := map[string]bool{}
	for name := root; name != "" && !seen[name]; {
		seen[name] = true
		proxy := proxies[name]
		if proxy == nil {
			break
		}
		switch proxy.Type() {
		case constant.LoadBalance, constant.Relay:
			return notificationRoute{Kind: "strategy", Group: notificationLabel(name)}
		case constant.URLTest, constant.Fallback:
			route = notificationRoute{Kind: "automatic", Group: notificationLabel(name)}
		case constant.Selector:
		default:
			route.Node = notificationLabel(name)
			if route.Node != "" {
				route.Delay = notificationDelay(proxy.DelayHistory(), time.Now())
			}
			if route.Kind != "automatic" {
				route.Kind = "selected"
			}
			return route
		}
		group, ok := adapterAs[outboundgroup.ProxyGroup](proxy)
		if !ok {
			break
		}
		name = group.Now()
	}
	return route
}

func notificationLabel(value string) string {
	if strings.Contains(value, "://") {
		return ""
	}
	text := []rune(strings.TrimSpace(strings.Map(func(r rune) rune {
		if unicode.IsControl(r) {
			return ' '
		}
		return r
	}, value)))
	if len(text) > 100 {
		return string(text[:99]) + "…"
	}
	return string(text)
}

func notificationDelay(history []constant.DelayHistory, now time.Time) uint16 {
	if len(history) == 0 {
		return 0
	}
	latest := history[len(history)-1]
	age := now.Sub(latest.Time)
	if age < 0 || age >= 15*time.Minute || latest.Delay == 0xffff {
		return 0
	}
	return latest.Delay
}
