// dcubby-bonjour announces a D-cubby server on the local network (Bonjour / mDNS):
//
//   - the service _dcubby._tcp, whose TXT record the Mac app reads when it lists the
//     servers it finds (url, version, ca);
//   - the name BONJOUR_NAME (dcubby.local), answered with the address of the network
//     interface each question arrives on, so it keeps working when the router gives the
//     server a new address.
//
// It runs with the host's network (network_mode: host): Docker's own networks don't carry
// multicast. Settings come from the environment, as docker-compose.yml passes them:
//
//	APP_URL                      https://dcubby.local (required)
//	APP_VERSION                  0.7.0
//	BONJOUR_NAME                 dcubby.local (default: the host part of APP_URL when it ends in .local, else dcubby.local)
//	BONJOUR_INSTANCE             the name people see in the list (default "D-cubby")
//	CADDY_LOCAL_CA_FINGERPRINT   SHA-256 of the LAN HTTPS root, for the TXT record
//	BONJOUR_DEBUG                1 to log every mDNS message
package main

import (
	"context"
	"fmt"
	"log"
	"net"
	"net/url"
	"os"
	"os/signal"
	"slices"
	"strconv"
	"strings"
	"syscall"
	"time"

	"github.com/brutella/dnssd"
	dnssdlog "github.com/brutella/dnssd/log"
)

const serviceType = "_dcubby._tcp"

// How often the network interfaces are looked at again, and how long to wait before
// trying a name that another device already uses.
var (
	interfaceCheck = time.Minute
	conflictRetry  = 10 * time.Minute
)

type settings struct {
	Instance string
	Host     string // without .local
	Port     int
	Text     map[string]string
}

func main() {
	cfg, err := load(os.Getenv)
	if err != nil {
		log.Fatalf("dcubby-bonjour: %v", err)
	}
	if os.Getenv("BONJOUR_DEBUG") == "1" {
		dnssdlog.Debug.Enable()
	} else {
		dnssdlog.Info.Disable() // network changes, which it handles itself
	}

	ctx, stop := signal.NotifyContext(context.Background(), syscall.SIGINT, syscall.SIGTERM)
	defer stop()

	if err := run(ctx, cfg); err != nil && ctx.Err() == nil {
		log.Fatalf("dcubby-bonjour: %v", err)
	}
}

// load reads the settings from the environment (getenv), and refuses what can't work.
func load(getenv func(string) string) (settings, error) {
	raw := strings.TrimSpace(getenv("APP_URL"))
	if raw == "" {
		return settings{}, fmt.Errorf("APP_URL is not set")
	}
	u, err := url.Parse(raw)
	if err != nil || (u.Scheme != "http" && u.Scheme != "https") || u.Hostname() == "" {
		return settings{}, fmt.Errorf("APP_URL %q is not an http(s) address", raw)
	}

	port := 443
	if u.Scheme == "http" {
		port = 80
	}
	if p := u.Port(); p != "" {
		if port, err = strconv.Atoi(p); err != nil || port <= 0 || port > 65535 {
			return settings{}, fmt.Errorf("APP_URL %q has an invalid port", raw)
		}
	}

	name := strings.ToLower(strings.TrimSpace(getenv("BONJOUR_NAME")))
	if name == "" {
		name = "dcubby.local"
		if h := strings.ToLower(u.Hostname()); strings.HasSuffix(h, ".local") {
			name = h
		}
	}
	name = strings.TrimSuffix(name, ".")
	host, ok := strings.CutSuffix(name, ".local")
	if !ok || host == "" || strings.Contains(host, ".") || !validLabel(host) {
		return settings{}, fmt.Errorf("BONJOUR_NAME %q must be one word followed by .local (like dcubby.local)", name)
	}

	instance := strings.TrimSpace(getenv("BONJOUR_INSTANCE"))
	if instance == "" {
		instance = "D-cubby"
	}

	text := map[string]string{"url": strings.TrimRight(raw, "/")}
	if v := strings.TrimSpace(getenv("APP_VERSION")); v != "" && v != "latest" {
		text["version"] = v
	}
	if fp := normalizeFingerprint(getenv("CADDY_LOCAL_CA_FINGERPRINT")); fp != "" {
		text["ca"] = fp
	}

	return settings{Instance: instance, Host: host, Port: port, Text: text}, nil
}

// validLabel: letters, digits and hyphens, not starting or ending with a hyphen, at most 63.
func validLabel(s string) bool {
	if len(s) > 63 || s[0] == '-' || s[len(s)-1] == '-' {
		return false
	}
	for _, r := range s {
		if !(r >= 'a' && r <= 'z' || r >= '0' && r <= '9' || r == '-') {
			return false
		}
	}
	return true
}

// normalizeFingerprint turns "59:13:24:..." or "591324..." into lowercase hex without colons;
// anything that isn't 64 hex digits is dropped.
func normalizeFingerprint(s string) string {
	s = strings.ToLower(strings.NewReplacer(":", "", " ", "").Replace(strings.TrimSpace(s)))
	if len(s) != 64 {
		return ""
	}
	for _, r := range s {
		if !(r >= '0' && r <= '9' || r >= 'a' && r <= 'f') {
			return ""
		}
	}
	return s
}

// lanInterfaces: the interfaces people's computers can reach this server on. Docker's
// bridges and the like are left out, so the name never answers with a container address.
func lanInterfaces() []string {
	ifaces, err := net.Interfaces()
	if err != nil {
		return nil
	}
	var names []string
	for _, ifi := range ifaces {
		if ifi.Flags&net.FlagUp == 0 || ifi.Flags&net.FlagMulticast == 0 || ifi.Flags&net.FlagLoopback != 0 {
			continue
		}
		if virtual(ifi.Name) {
			continue
		}
		addrs, err := ifi.Addrs()
		if err != nil || !hasIPv4(addrs) {
			continue
		}
		names = append(names, ifi.Name)
	}
	slices.Sort(names)
	return names
}

func virtual(name string) bool {
	for _, prefix := range []string{"docker", "br-", "veth", "virbr", "cni", "flannel", "cali", "vxlan", "tun", "tap", "wg", "tailscale", "zt", "utun", "awdl", "llw", "bridge", "vnet", "lxc", "lxd"} {
		if strings.HasPrefix(name, prefix) {
			return true
		}
	}
	return false
}

func hasIPv4(addrs []net.Addr) bool {
	for _, a := range addrs {
		if ipnet, ok := a.(*net.IPNet); ok && ipnet.IP.To4() != nil && !ipnet.IP.IsLoopback() {
			return true
		}
	}
	return false
}

func run(ctx context.Context, cfg settings) error {
	responder, err := dnssd.NewResponder()
	if err != nil {
		return fmt.Errorf("can't listen for mDNS (UDP 5353): %w", err)
	}

	errs := make(chan error, 1)
	go func() { errs <- responder.Respond(ctx) }()

	var (
		handle      dnssd.ServiceHandle
		ifaces      []string
		retryAfter  time.Time
		lastWarning string
	)
	warn := func(msg string) {
		if msg != lastWarning {
			log.Print(msg)
			lastWarning = msg
		}
	}
	withdraw := func() {
		if handle != nil {
			responder.Remove(handle)
			handle = nil
		}
	}
	publish := func() {
		current := lanInterfaces()
		if handle != nil && slices.Equal(current, ifaces) {
			return
		}
		if handle == nil && time.Now().Before(retryAfter) {
			return
		}
		withdraw()
		ifaces = current
		if len(ifaces) == 0 {
			warn("dcubby-bonjour: no network interface to announce on yet; waiting")
			return
		}
		svc, err := dnssd.NewService(dnssd.Config{
			Name: cfg.Instance, Type: serviceType, Host: cfg.Host,
			Port: cfg.Port, Text: cfg.Text, Ifaces: ifaces,
		})
		if err != nil {
			warn("dcubby-bonjour: " + err.Error())
			return
		}
		// Probing renames the host on a conflict (dcubby-2). The certificate and the url in
		// the TXT record are for the configured name, so check first and don't announce
		// under another one. (Add probes again, then announces.)
		probeCtx, cancel := context.WithTimeout(ctx, 30*time.Second)
		probed, err := dnssd.ProbeService(probeCtx, svc)
		cancel()
		if err != nil {
			warn("dcubby-bonjour: " + err.Error())
			return
		}
		if probed.Host != cfg.Host {
			retryAfter = time.Now().Add(conflictRetry)
			warn(fmt.Sprintf("dcubby-bonjour: another device on this network already uses %s.local, so this server isn't announced. "+
				"Rename that device, or choose another name with dcubby reconfigure. Trying again every %s.", cfg.Host, conflictRetry))
			return
		}
		h, err := responder.Add(svc)
		if err != nil {
			warn("dcubby-bonjour: " + err.Error())
			return
		}
		handle = h
		log.Printf("dcubby-bonjour: announcing %q (%s) as %s.local, port %d, on %s",
			h.Service().Name, serviceType, cfg.Host, cfg.Port, strings.Join(ifaces, ", "))
		lastWarning = ""
	}

	// Respond must be running before Add, which probes on the live connection.
	time.Sleep(500 * time.Millisecond)
	publish()
	ticker := time.NewTicker(interfaceCheck)
	defer ticker.Stop()
	for {
		select {
		case <-ctx.Done():
			withdraw() // sends goodbyes, so browsers drop the entry at once
			time.Sleep(300 * time.Millisecond)
			return nil
		case err := <-errs:
			return err
		case <-ticker.C:
			publish()
		}
	}
}
