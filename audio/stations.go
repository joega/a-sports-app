package main

import (
	_ "embed"
	"encoding/json"
	"errors"
	"net"
	"net/url"
	"os"
	"regexp"
	"strconv"
	"strings"
	"unicode"
)

//go:embed stations.json
var stationData []byte

var customID = regexp.MustCompile(`^custom-[a-z0-9-]{1,64}$`)

var stations = func() map[string]string {
	var rows []struct{ ID, StreamURL string }
	if err := json.Unmarshal(stationData, &rows); err != nil {
		panic("invalid station catalog")
	}
	result := make(map[string]string, len(rows))
	for _, row := range rows {
		if row.ID == "" || customID.MatchString(row.ID) || result[row.ID] != "" || !validStreamURL(row.StreamURL) {
			panic("invalid station entry")
		}
		result[row.ID] = row.StreamURL
	}
	return result
}()

func validStreamURL(addr string) bool {
	if len(addr) > 2048 || strings.ContainsAny(addr, "#\\") || strings.IndexFunc(addr, unicode.IsSpace) >= 0 {
		return false
	}
	u, err := url.Parse(addr)
	if err != nil || (u.Scheme != "http" && u.Scheme != "https") || u.Hostname() == "" || u.User != nil || strings.HasSuffix(u.Host, ":") {
		return false
	}
	if port := u.Port(); port != "" {
		n, err := strconv.ParseUint(port, 10, 16)
		if err != nil || n == 0 {
			return false
		}
	}
	return true
}

func stationURL(id, custom string) (string, error) {
	if customID.MatchString(id) && validStreamURL(custom) {
		return custom, nil
	}
	addr, ok := stations[id]
	if !ok || custom != "" {
		return "", errors.New("invalid station")
	}
	var key string
	switch id {
	case "weei-fm":
		key = "A_SPORTS_APP_WEEI_URL"
	case "wbz-fm":
		key = "A_SPORTS_APP_WBZ_URL"
	default:
		return addr, nil
	}
	if local, ok := os.LookupEnv(key); ok {
		u, err := url.Parse(local)
		if err != nil || u.Scheme != "http" || !net.ParseIP(u.Hostname()).IsLoopback() || u.User != nil {
			return "", errors.New("invalid local stream")
		}
		return local, nil
	}
	return addr, nil
}
