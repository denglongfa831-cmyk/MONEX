package core

import (
	"github.com/metacubex/mihomo/constant"
	"github.com/metacubex/mihomo/tunnel"
)

func GetNotificationRoute() string {
	defer recoverExport("getNotificationRoute")
	if !configMu.TryLock() {
		return ""
	}
	defer configMu.Unlock()
	selectMu.Lock()
	defer selectMu.Unlock()
	mode := tunnel.Mode()
	proxies := tunnel.AllProxies()
	root := globalProxyName
	switch mode {
	case tunnel.Direct:
		return marshalResult(notificationRoute{Kind: "direct"})
	case tunnel.Rule:
		root = ""
		for _, rule := range tunnel.Rules() {
			if wrapped, ok := rule.(constant.RuleWrapper); ok && wrapped.IsDisabled() {
				continue
			}
			switch target := rule.Adapter(); target {
			case "", "DIRECT", "REJECT", "REJECT-DROP":
			default:
				if root != "" && root != target {
					return marshalResult(notificationRoute{Kind: "rules"})
				}
				root = target
			}
		}
		if root == "" {
			return marshalResult(notificationRoute{Kind: "rules"})
		}
	}
	return marshalResult(readNotificationRoute(root, proxies))
}
