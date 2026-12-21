package sonos

import (
	"context"
	"encoding/xml"
	"errors"
	"io"
	"net/http"
	"net/netip"
	"strings"
	"time"
)

var ErrUnavailable = errors.New("Sonos room unavailable")
var ErrNoStream = errors.New("Sonos did not request audio")

func newClient(timeout time.Duration) *http.Client {
	return &http.Client{
		Timeout: timeout,
		Transport: &http.Transport{
			DisableCompression:     true,
			MaxResponseHeaderBytes: 16 << 10,
			IdleConnTimeout:        10 * time.Second,
		},
		CheckRedirect: func(*http.Request, []*http.Request) error { return http.ErrUseLastResponse },
	}
}

const envelopeNS = "http://schemas.xmlsoap.org/soap/envelope/"

type soapResponse struct {
	expected xml.Name
	result   any
	received bool
}

func (s *soapResponse) UnmarshalXML(d *xml.Decoder, start xml.StartElement) error {
	if s.received || start.Name != s.expected {
		return ErrUnavailable
	}
	s.received = true
	if s.result == nil {
		return d.Skip()
	}
	return d.DecodeElement(s.result, &start)
}

// Only the discovered peer is contacted. Paths, actions and XML arguments
// are built locally, never copied from device descriptions or redirects.
func soap(ctx context.Context, client *http.Client, addr netip.AddrPort, path, service, action, args string, result any) error {
	body := `<s:Envelope xmlns:s="` + envelopeNS + `" s:encodingStyle="http://schemas.xmlsoap.org/soap/encoding/"><s:Body><u:` +
		action + ` xmlns:u="` + service + `">` + args + `</u:` + action + `></s:Body></s:Envelope>`
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, "http://"+addr.String()+path, strings.NewReader(body))
	if err != nil {
		return ErrUnavailable
	}
	req.Header.Set("Content-Type", `text/xml; charset="utf-8"`)
	req.Header.Set("SOAPAction", `"`+service+"#"+action+`"`)
	resp, err := client.Do(req)
	if err != nil {
		return ErrUnavailable
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		return ErrUnavailable
	}
	const limit = 256 << 10
	data, err := io.ReadAll(io.LimitReader(resp.Body, limit+1))
	if err != nil || len(data) > limit {
		return ErrUnavailable
	}
	var reply struct {
		XMLName xml.Name `xml:"http://schemas.xmlsoap.org/soap/envelope/ Envelope"`
		Body    struct {
			Response soapResponse `xml:",any"`
		} `xml:"http://schemas.xmlsoap.org/soap/envelope/ Body"`
	}
	reply.Body.Response = soapResponse{expected: xml.Name{Space: service, Local: action + "Response"}, result: result}
	if xml.Unmarshal(data, &reply) != nil || !reply.Body.Response.received {
		return ErrUnavailable
	}
	return nil
}
