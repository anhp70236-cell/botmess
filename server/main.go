// MWRE ESP — distribution server
//
// Chuc nang:
//   GET  /                          trang gioi thieu + huong dan cai
//   GET  /install                   trang cai dat (itms-services OTA)
//   GET  /manifest.plist            manifest sinh dong cho OTA
//   GET  /api/v1/config             client kiem tra version / feature flag
//   POST /api/v1/auth               {key} -> {token} (HMAC, het han)
//   GET  /dl/<file>?token=...       tai file (ipa/deb/dylib) co kiem tra quyen
//   GET  /healthz
//   GET  /admin                     thong ke (basic auth)
//
// Build:  go build -o mwre-server .
// Chay:   ./mwre-server -addr :8080 -data ./data
package main

import (
	"crypto/hmac"
	"crypto/sha256"
	"embed"
	"encoding/base64"
	"encoding/hex"
	"encoding/json"
	"flag"
	"fmt"
	"html/template"
	"log"
	"net"
	"net/http"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"sync"
	"time"
)

//go:embed static
var staticFS embed.FS

// ---------------------------------------------------------------- config
type Config struct {
	BaseURL   string   `json:"base_url"`   // vd https://esp.ban.com
	Secret    string   `json:"secret"`     // doi truoc khi chay that
	Title     string   `json:"title"`
	Version   string   `json:"version"`    // version client moi nhat
	BundleID  string   `json:"bundle_id"`  // bundle id cua app da inject
	IPA       string   `json:"ipa"`        // ten file ipa trong thu muc data
	Public    bool     `json:"public"`     // true = cho tai khong can key
	Keys      []string `json:"keys"`       // danh sach key hop le
	AdminUser string   `json:"admin_user"`
	AdminPass string   `json:"admin_pass"`
	TokenTTL  int      `json:"token_ttl_minutes"`
}

func defaultConfig() Config {
	return Config{
		BaseURL:   "http://localhost:8080",
		Secret:    "doi-cai-nay-di",
		Title:     "MWRE ESP",
		Version:   "1.0.74",
		BundleID:  "com.mini.world.royale",
		IPA:       "MWREESP.ipa",
		Public:    false,
		Keys:      []string{"TEST-1234"},
		AdminUser: "admin",
		AdminPass: "admin",
		TokenTTL:  1440,
	}
}

type Server struct {
	cfg    Config
	data   string
	mu     sync.RWMutex
	stats  map[string]int64
	limit  map[string]*bucket
	limMu  sync.Mutex
	startT time.Time
}

type bucket struct {
	n    int
	last time.Time
}

func loadConfig(path string) (Config, error) {
	c := defaultConfig()
	b, err := os.ReadFile(path)
	if err != nil {
		if os.IsNotExist(err) {
			out, _ := json.MarshalIndent(c, "", "  ")
			_ = os.WriteFile(path, out, 0600)
			return c, nil
		}
		return c, err
	}
	if err := json.Unmarshal(b, &c); err != nil {
		return c, err
	}
	return c, nil
}

// ---------------------------------------------------------------- helpers
func (s *Server) count(key string) {
	s.mu.Lock()
	s.stats[key]++
	s.mu.Unlock()
}

func (s *Server) allow(ip string, perMin int) bool {
	s.limMu.Lock()
	defer s.limMu.Unlock()
	now := time.Now()
	b, ok := s.limit[ip]
	if !ok || now.Sub(b.last) > time.Minute {
		s.limit[ip] = &bucket{n: 1, last: now}
		return true
	}
	if b.n >= perMin {
		return false
	}
	b.n++
	return true
}

func clientIP(r *http.Request) string {
	if v := r.Header.Get("X-Forwarded-For"); v != "" {
		return strings.TrimSpace(strings.Split(v, ",")[0])
	}
	h, _, err := net.SplitHostPort(r.RemoteAddr)
	if err != nil {
		return r.RemoteAddr
	}
	return h
}

func (s *Server) sign(payload string) string {
	m := hmac.New(sha256.New, []byte(s.cfg.Secret))
	m.Write([]byte(payload))
	return hex.EncodeToString(m.Sum(nil))
}

func (s *Server) makeToken(key string) (string, int64) {
	exp := time.Now().Add(time.Duration(s.cfg.TokenTTL) * time.Minute).Unix()
	payload := fmt.Sprintf("%s|%d", key, exp)
	return base64.RawURLEncoding.EncodeToString([]byte(payload)) + "." + s.sign(payload), exp
}

func (s *Server) checkToken(tok string) bool {
	parts := strings.SplitN(tok, ".", 2)
	if len(parts) != 2 {
		return false
	}
	raw, err := base64.RawURLEncoding.DecodeString(parts[0])
	if err != nil {
		return false
	}
	if !hmac.Equal([]byte(s.sign(string(raw))), []byte(parts[1])) {
		return false
	}
	f := strings.SplitN(string(raw), "|", 2)
	if len(f) != 2 {
		return false
	}
	exp, err := strconv.ParseInt(f[1], 10, 64)
	if err != nil || time.Now().Unix() > exp {
		return false
	}
	for _, k := range s.cfg.Keys {
		if k == f[0] {
			return true
		}
	}
	return false
}

func (s *Server) validKey(k string) bool {
	for _, x := range s.cfg.Keys {
		if hmac.Equal([]byte(x), []byte(k)) {
			return true
		}
	}
	return false
}

// ---------------------------------------------------------------- handlers
func (s *Server) page(name string) (*template.Template, error) {
	b, err := staticFS.ReadFile("static/" + name)
	if err != nil {
		return nil, err
	}
	return template.New(name).Parse(string(b))
}

func (s *Server) handleIndex(w http.ResponseWriter, r *http.Request) {
	s.count("index")
	t, err := s.page("index.html")
	if err != nil {
		http.Error(w, "template error", 500)
		return
	}
	_ = t.Execute(w, map[string]any{
		"Title":   s.cfg.Title,
		"Version": s.cfg.Version,
		"Base":    s.cfg.BaseURL,
	})
}

func (s *Server) handleInstall(w http.ResponseWriter, r *http.Request) {
	s.count("install")
	t, err := s.page("install.html")
	if err != nil {
		http.Error(w, "template error", 500)
		return
	}
	_ = t.Execute(w, map[string]any{
		"Title":   s.cfg.Title,
		"Version": s.cfg.Version,
		"Base":    s.cfg.BaseURL,
		"Public":  s.cfg.Public,
	})
}

func (s *Server) handleManifest(w http.ResponseWriter, r *http.Request) {
	s.count("manifest")
	dl := s.cfg.BaseURL + "/dl/" + s.cfg.IPA
	if !s.cfg.Public {
		dl += "?token=" + r.URL.Query().Get("token")
	}
	w.Header().Set("Content-Type", "text/xml; charset=utf-8")
	// OTA manifest — iOS doc file nay khi bam itms-services://
	fmt.Fprintf(w, `<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>items</key>
  <array>
    <dict>
      <key>assets</key>
      <array>
        <dict>
          <key>kind</key><string>software-package</string>
          <key>url</key><string>%s</string>
        </dict>
      </array>
      <key>metadata</key>
      <dict>
        <key>bundle-identifier</key><string>%s</string>
        <key>bundle-version</key><string>%s</string>
        <key>kind</key><string>software</string>
        <key>title</key><string>%s</string>
      </dict>
    </dict>
  </array>
</dict>
</plist>`, dl, s.cfg.BundleID, s.cfg.Version, s.cfg.Title)
}

func (s *Server) handleConfig(w http.ResponseWriter, r *http.Request) {
	s.count("config")
	writeJSON(w, 200, map[string]any{
		"ok":       true,
		"version":  s.cfg.Version,
		"esp":      map[string]any{"box": true, "name": true, "hp": true, "bot": true, "team": false},
		"features": []string{"esp", "menu", "panic", "stealth"},
		"notes":    "cap nhat dylib khi version doi",
	})
}

func (s *Server) handleAuth(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		writeJSON(w, 405, map[string]any{"ok": false, "error": "method"})
		return
	}
	if !s.allow(clientIP(r), 20) {
		writeJSON(w, 429, map[string]any{"ok": false, "error": "rate"})
		return
	}
	var body struct {
		Key string `json:"key"`
	}
	if err := json.NewDecoder(http.MaxBytesReader(w, r.Body, 4096)).Decode(&body); err != nil {
		writeJSON(w, 400, map[string]any{"ok": false, "error": "json"})
		return
	}
	if !s.validKey(strings.TrimSpace(body.Key)) {
		s.count("auth_fail")
		writeJSON(w, 403, map[string]any{"ok": false, "error": "key"})
		return
	}
	s.count("auth_ok")
	tok, exp := s.makeToken(strings.TrimSpace(body.Key))
	writeJSON(w, 200, map[string]any{"ok": true, "token": tok, "exp": exp})
}

func (s *Server) handleDownload(w http.ResponseWriter, r *http.Request) {
	name := strings.TrimPrefix(r.URL.Path, "/dl/")
	if name == "" || strings.Contains(name, "..") || strings.Contains(name, "/") {
		http.Error(w, "bad file", 400)
		return
	}
	if !s.cfg.Public && !s.checkToken(r.URL.Query().Get("token")) {
		s.count("dl_denied")
		http.Error(w, "can key hop le", 403)
		return
	}
	p := filepath.Join(s.data, filepath.Base(name))
	f, err := os.Open(p)
	if err != nil {
		http.NotFound(w, r)
		return
	}
	defer f.Close()
	st, _ := f.Stat()
	s.count("dl_" + filepath.Ext(name))
	w.Header().Set("Content-Type", "application/octet-stream")
	w.Header().Set("Content-Disposition", `attachment; filename="`+filepath.Base(name)+`"`)
	http.ServeContent(w, r, filepath.Base(name), st.ModTime(), f)
}

func (s *Server) handleAdmin(w http.ResponseWriter, r *http.Request) {
	u, p, ok := r.BasicAuth()
	if !ok || u != s.cfg.AdminUser || p != s.cfg.AdminPass {
		w.Header().Set("WWW-Authenticate", `Basic realm="mwre"`)
		http.Error(w, "auth", 401)
		return
	}
	s.mu.RLock()
	cp := make(map[string]int64, len(s.stats))
	for k, v := range s.stats {
		cp[k] = v
	}
	s.mu.RUnlock()

	w.Header().Set("Content-Type", "text/html; charset=utf-8")
	fmt.Fprintf(w, "<html><meta charset=utf-8><body style='font-family:ui-monospace;background:#111;color:#eee;padding:24px'>")
	fmt.Fprintf(w, "<h3>%s — uptime %s</h3><table cellpadding=6>", s.cfg.Title, time.Since(s.startT).Round(time.Second))
	for k, v := range cp {
		fmt.Fprintf(w, "<tr><td>%s</td><td>%d</td></tr>", k, v)
	}
	fmt.Fprintf(w, "</table></body></html>")
}

func writeJSON(w http.ResponseWriter, code int, v any) {
	w.Header().Set("Content-Type", "application/json; charset=utf-8")
	w.WriteHeader(code)
	_ = json.NewEncoder(w).Encode(v)
}

// ---------------------------------------------------------------- main
func main() {
	addr := flag.String("addr", ":8080", "dia chi listen")
	data := flag.String("data", "./data", "thu muc chua file phat hanh + config")
	flag.Parse()

	cfgPath := filepath.Join(*data, "config.json")
	cfg, err := loadConfig(cfgPath)
	if err != nil {
		log.Fatalf("config: %v", err)
	}
	if cfg.Secret == "doi-cai-nay-di" {
		log.Println("[!] canh bao: secret van la mac dinh — doi trong config.json")
	}

	s := &Server{
		cfg:    cfg,
		data:   *data,
		stats:  map[string]int64{},
		limit:  map[string]*bucket{},
		startT: time.Now(),
	}

	mux := http.NewServeMux()
	mux.HandleFunc("/", s.handleIndex)
	mux.HandleFunc("/install", s.handleInstall)
	mux.HandleFunc("/manifest.plist", s.handleManifest)
	mux.HandleFunc("/api/v1/config", s.handleConfig)
	mux.HandleFunc("/api/v1/auth", s.handleAuth)
	mux.HandleFunc("/dl/", s.handleDownload)
	mux.HandleFunc("/admin", s.handleAdmin)
	mux.HandleFunc("/healthz", func(w http.ResponseWriter, r *http.Request) {
		w.Write([]byte("ok"))
	})

	srv := &http.Server{
		Addr:              *addr,
		Handler:           logMW(mux),
		ReadHeaderTimeout: 8 * time.Second,
		ReadTimeout:       30 * time.Second,
		WriteTimeout:      0, // cho phep tai file lon
		IdleTimeout:       120 * time.Second,
	}

	log.Printf("%s v%s — http://0.0.0.0%s  (data=%s)", cfg.Title, cfg.Version, *addr, *data)
	log.Fatal(srv.ListenAndServe())
}

func logMW(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		t := time.Now()
		next.ServeHTTP(w, r)
		if !strings.HasPrefix(r.URL.Path, "/healthz") {
			log.Printf("%s %s %s %s", clientIP(r), r.Method, r.URL.Path, time.Since(t).Round(time.Millisecond))
		}
	})
}
