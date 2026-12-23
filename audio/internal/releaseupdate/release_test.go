package releaseupdate

import (
	"bytes"
	"context"
	"crypto/ed25519"
	"crypto/sha256"
	"encoding/base64"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"net/http"
	"net/http/httptest"
	"net/url"
	"os"
	"path/filepath"
	"runtime"
	"strings"
	"testing"
)

const linux = "linux-x86_64"
const version = "1.10.0"

func write(t *testing.T, path string, data []byte) {
	t.Helper()
	if err := os.WriteFile(path, data, 0600); err != nil {
		t.Fatal(err)
	}
}
func fixture(t *testing.T, target, v string) string {
	t.Helper()
	name := archiveName(v, target)
	path := filepath.Join(t.TempDir(), name)
	data := []byte("fixture " + name)
	hash := sha256.Sum256(data)
	info := fileInfo{int64(len(data)), hex.EncodeToString(hash[:])}
	dir, suffix := "usr/bin/", ""
	if strings.HasPrefix(target, "macos-") {
		dir = "a-sports-app.app/Contents/MacOS/"
	}
	if strings.HasPrefix(target, "windows-") {
		dir, suffix = "bin/", ".exe"
	}
	report := inventory{Format: 1, Archive: name, SHA256: info.SHA256, Version: v, Files: map[string]fileInfo{dir + "a-sports-app" + suffix: info, dir + "a-sports-audio" + suffix: info}}
	raw, err := json.Marshal(report)
	if err != nil {
		t.Fatal(err)
	}
	write(t, path, data)
	write(t, path+inventorySuffix, raw)
	return path
}
func keys(t *testing.T) (string, ed25519.PrivateKey) {
	t.Helper()
	pub, key, err := ed25519.GenerateKey(nil)
	if err != nil {
		t.Fatal(err)
	}
	return base64.StdEncoding.EncodeToString(pub), key
}
func signed(t *testing.T, key ed25519.PrivateKey, paths ...string) []byte {
	t.Helper()
	raw, err := Sign(key, paths)
	if err != nil {
		t.Fatal(err)
	}
	return raw
}

type fixtureTransport struct{ server *url.URL }

func (f fixtureTransport) RoundTrip(req *http.Request) (*http.Response, error) {
	if req.URL.Scheme != "https" || req.URL.Host != "github.com" || req.URL.RawQuery != "" {
		return nil, errors.New("unexpected URL")
	}
	r := req.Clone(req.Context())
	r.URL.Scheme, r.URL.Host = f.server.Scheme, f.server.Host
	return http.DefaultTransport.RoundTrip(r)
}

func serve(t *testing.T, path string, raw []byte, damage string) source {
	t.Helper()
	base := "/joega/a-sports-app/releases/"
	download := base + "download/v" + version + "/" + filepath.Base(path)
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		switch r.URL.Path {
		case base + "latest/download/update.json":
			if damage == "redirect" {
				http.Redirect(w, r, "https://example.org/update.json", 302)
				return
			}
			w.Write(raw)
		case download, download + inventorySuffix:
			suffix := strings.TrimPrefix(r.URL.Path, download)
			body, err := os.ReadFile(path + suffix)
			if err != nil {
				t.Error(err)
				w.WriteHeader(500)
				return
			}
			if damage == "corrupt"+suffix {
				body[0] ^= 1
			}
			if damage == "truncated" {
				body = body[:len(body)-1]
			}
			if damage == "extra" {
				w.(http.Flusher).Flush()
				body = append(body, 1)
			}
			if damage == "missing" {
				http.NotFound(w, r)
				return
			}
			w.Write(body)
		default:
			t.Errorf("unexpected request %s", r.URL)
			http.NotFound(w, r)
		}
	}))
	t.Cleanup(server.Close)
	u, err := url.Parse(server.URL)
	if err != nil {
		t.Fatal(err)
	}
	return source{fixtureTransport{u}}
}

func TestReleaseRoundTrip(t *testing.T) {
	pin, key := keys(t)
	var paths []string
	for target := range extensions {
		paths = append(paths, fixture(t, target, version))
	}
	raw := signed(t, key, paths...)
	for _, path := range paths {
		_, a, err := inspect(path)
		if err != nil {
			t.Fatal(err)
		}
		t.Run(a.Target, func(t *testing.T) {
			s := serve(t, path, raw, "")
			r, err := s.check(t.Context(), pin, "1.9.99", a.Target)
			if err != nil || !r.Available || r.Version != version || r.Archive != filepath.Base(path) || r.ArchiveSHA != a.Archive.SHA256 || r.InventorySHA != a.Inventory.SHA256 {
				t.Fatal(r.Version, err)
			}
			parent := t.TempDir()
			dst, err := s.download(t.Context(), r, parent)
			if err != nil || !filepath.IsAbs(dst) || filepath.Dir(filepath.Dir(dst)) != parent {
				t.Fatal(dst, err)
			}
			for _, suffix := range []string{"", inventorySuffix} {
				got, err := os.ReadFile(dst + suffix)
				want, _ := os.ReadFile(path + suffix)
				if err != nil || !bytes.Equal(got, want) {
					t.Fatal("staged asset differs", err)
				}
			}
			if runtime.GOOS != "windows" {
				dir, _ := os.Stat(filepath.Dir(dst))
				file, _ := os.Stat(dst)
				if dir.Mode().Perm() != 0700 || file.Mode().Perm()&0077 != 0 || (file.Mode()&0100 != 0) != (a.Target == linux) {
					t.Fatal("unsafe stage permissions")
				}
			}
			staged := filepath.Join(filepath.Dir(dst), "update.json")
			offline, err := ReadStaged(staged, pin, "v1.9.0", a.Target)
			if err != nil || !offline.Available || offline.ArchiveSHA != r.ArchiveSHA {
				t.Fatal(err)
			}
			write(t, staged, bytes.ReplaceAll(raw, []byte(version), []byte("1.11.0")))
			if _, err = ReadStaged(staged, pin, "1.9.0", a.Target); err == nil {
				t.Fatal("accepted modified staged signature")
			}
		})
	}
}
func TestVersionAndSignature(t *testing.T) {
	pin, key := keys(t)
	path := fixture(t, linux, version)
	raw := signed(t, key, path)
	for _, installed := range []string{"1.10.0", "v1.10.1", "2.0.0"} {
		r, err := resolve(raw, pin, installed, linux)
		if err != nil || r.Available {
			t.Fatal("offered downgrade or reinstall", err)
		}
	}
	if r, err := resolve(raw, pin, "0.0.1", "macos-arm64"); err != nil || r.Available || r.Version != "" {
		t.Fatal("missing platform", err)
	}
	for _, v := range []string{"01.2.3", "1.2", "v1.2.3-rc1", "1.2.3+dev", "1.2.3/..", "4294967296.0.0", "1.2.3\n"} {
		if _, err := resolve(raw, pin, v, linux); err == nil {
			t.Error("invalid installed version", v)
		}
	}
	wrong, _ := keys(t)
	for _, k := range []string{"", wrong, pin + "\n", "bad"} {
		if _, err := resolve(raw, k, "0.1.0", linux); err == nil {
			t.Fatal("accepted invalid key")
		}
	}
	for _, malformed := range [][]byte{
		bytes.ReplaceAll(raw, []byte(version), []byte("1.11.0")),
		bytes.Replace(raw, []byte(`"schema":1`), []byte(`"schema":1,"schema":1`), 1),
		bytes.Replace(raw, []byte(`"schema":1`), []byte(`"url":"https://example.org","schema":1`), 1),
		append(raw, '!'), bytes.Repeat([]byte{' '}, maxManifest+1),
	} {
		if _, err := resolve(malformed, pin, "0.1.0", linux); err == nil {
			t.Fatal("accepted invalid manifest")
		}
	}
	for i, mutate := range []func(*manifest){
		func(m *manifest) { m.Schema++ }, func(m *manifest) { m.Repository = "other/project" },
		func(m *manifest) { m.Tag = version }, func(m *manifest) { m.Tag += "-dev" },
		func(m *manifest) { m.Assets = append(m.Assets, m.Assets[0]) },
		func(m *manifest) { m.Assets[0].Target = "../other" },
		func(m *manifest) { m.Assets[0].Archive.Size = maxArchive + 1 },
		func(m *manifest) { m.Assets[0].Inventory.Size = 0 },
		func(m *manifest) { m.Assets[0].Archive.SHA256 = "bad" },
	} {
		var e envelope
		if err := json.Unmarshal(raw, &e); err != nil {
			t.Fatal(err)
		}
		mutate(&e.Manifest)
		body, _ := json.Marshal(e.Manifest)
		e.Signature = ed25519.Sign(key, body)
		invalid, _ := json.Marshal(e)
		if _, err := resolve(invalid, pin, "0.1.0", linux); err == nil {
			t.Error("accepted signed malformed manifest", i)
		}
	}
}

func TestFailedDownloadCleansStage(t *testing.T) {
	pin, key := keys(t)
	path := fixture(t, linux, version)
	raw := signed(t, key, path)
	r, err := resolve(raw, pin, "1.0.0", linux)
	if err != nil {
		t.Fatal(err)
	}
	for _, damage := range []string{"corrupt", "corrupt" + inventorySuffix, "extra", "truncated", "missing", "cancel"} {
		t.Run(damage, func(t *testing.T) {
			s := serve(t, path, raw, damage)
			parent := t.TempDir()
			ctx, cancel := context.WithCancel(t.Context())
			defer cancel()
			if damage == "cancel" {
				cancel()
			}
			if _, err := s.download(ctx, r, parent); err == nil {
				t.Fatal("accepted incomplete download")
			}
			if entries, err := os.ReadDir(parent); err != nil || len(entries) != 0 {
				t.Fatal("left partial staging", err)
			}
		})
	}
	if _, err = Download(t.Context(), Release{Available: true, Version: version}, t.TempDir()); err == nil {
		t.Fatal("accepted forged release")
	}
	for _, damage := range []string{"redirect", "overflow"} {
		if damage == "overflow" {
			raw = append(raw, bytes.Repeat([]byte{' '}, maxManifest)...)
		}
		if _, err = serve(t, path, raw, damage).check(t.Context(), pin, "1.0.0", linux); err == nil {
			t.Fatal(damage)
		}
	}
}

func TestRedirects(t *testing.T) {
	for _, host := range []string{"https://release-assets.githubusercontent.com/asset", "https://objects.githubusercontent.com/asset", releases + "download/v1.0.0/update.json"} {
		req, _ := http.NewRequest("GET", host, nil)
		if redirect(req, nil) != nil || redirect(req, make([]*http.Request, 5)) == nil {
			t.Error(host)
		}
	}
	for _, host := range []string{"http://release-assets.githubusercontent.com", "https://github.com/other/project", "https://user@objects.githubusercontent.com", "https://objects.githubusercontent.com:444", "https://objects.githubusercontent.com.example.org"} {
		req, _ := http.NewRequest("GET", host, nil)
		if redirect(req, nil) == nil {
			t.Error(host)
		}
	}
}
func TestSignerRejectsUnreviewedPairs(t *testing.T) {
	_, key := keys(t)
	path := fixture(t, linux, version)
	for i, paths := range [][]string{nil, {path, path}, {path, fixture(t, "macos-arm64", "2.0.0")}, {filepath.Join(t.TempDir(), "malformed.zip")}} {
		if _, err := Sign(key, paths); err == nil {
			t.Error("signed invalid inputs", i)
		}
	}
	for _, field := range []string{"version", "sha256", "archive", "a-sports-audio", "a-sports-app"} {
		t.Run(field, func(t *testing.T) {
			path := fixture(t, linux, version)
			data, _ := os.ReadFile(path + inventorySuffix)
			data = bytes.ReplaceAll(data, []byte(field), []byte(fmt.Sprintf("bad-%s", field)))
			write(t, path+inventorySuffix, data)
			if _, err := Sign(key, []string{path}); err == nil {
				t.Fatal("signed mismatched inventory")
			}
		})
	}
	write(t, path, []byte("changed"))
	if _, err := Sign(key, []string{path}); err == nil {
		t.Fatal("signed changed archive")
	}
}

func TestVerifyStaged(t *testing.T) {
	pin, key := keys(t)
	path := fixture(t, linux, version)
	r, err := resolve(signed(t, key, path), pin, "0.1.0", linux)
	if err != nil {
		t.Fatal(err)
	}
	if err = VerifyStaged(path, r); err != nil {
		t.Fatal(err)
	}
	if err = VerifyStaged(fixture(t, "macos-arm64", version), r); err == nil {
		t.Fatal("accepted wrong target")
	}
	for _, suffix := range []string{"", inventorySuffix} {
		name := path + suffix
		data, err := os.ReadFile(name)
		if err != nil {
			t.Fatal(err)
		}
		write(t, name, append(data, ' '))
		if err = VerifyStaged(path, r); err == nil {
			t.Fatal("accepted changed file")
		}
		write(t, name, data)
		if runtime.GOOS != "windows" {
			if err = os.Rename(name, name+".real"); err != nil {
				t.Fatal(err)
			}
			if err = os.Symlink(name+".real", name); err != nil {
				t.Fatal(err)
			}
			if err = VerifyStaged(path, r); err == nil {
				t.Fatal("followed symlink")
			}
			if err = os.Rename(name+".real", name); err != nil {
				t.Fatal(err)
			}
		}
	}
}
