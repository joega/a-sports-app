// Command sign-update runs offline. Keep the generated seed outside the checkout.
package main

import (
	"crypto/ed25519"
	"encoding/base64"
	"errors"
	"flag"
	"fmt"
	"os"
	"strings"

	"github.com/joega/a-sports-app/audio/internal/releaseupdate"
)

func main() {
	generate := flag.Bool("generate", false, "generate a new signing keypair")
	private := flag.String("private", "", "path to private base64 Ed25519 seed")
	public := flag.String("public", "", "new public key file (generation only)")
	out := flag.String("out", "", "new update.json path (signing only)")
	flag.Usage = func() {
		fmt.Fprintln(os.Stderr, "sign-update -generate -private SEED -public PUB\nsign-update -private SEED -out update.json ARCHIVE...")
	}
	flag.Parse()
	if *private == "" || (*generate && (*public == "" || *out != "" || flag.NArg() != 0)) || (!*generate && (*public != "" || *out == "" || flag.NArg() == 0)) {
		flag.Usage()
		os.Exit(2)
	}
	var err error
	if *generate {
		err = generateKeys(*private, *public)
	} else {
		err = sign(*private, *out, flag.Args())
	}
	if err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
}

func save(path string, data []byte) error {
	f, err := os.OpenFile(path, os.O_WRONLY|os.O_CREATE|os.O_EXCL, 0600)
	if err != nil {
		return err
	}
	_, err = f.Write(append(data, '\n'))
	if err = errors.Join(err, f.Sync(), f.Close()); err != nil {
		_ = os.Remove(path)
	}
	return err
}
func generateKeys(private, public string) error {
	pub, key, err := ed25519.GenerateKey(nil)
	if err != nil {
		return err
	}
	pin := base64.StdEncoding.EncodeToString(pub)
	if err = save(private, []byte(base64.StdEncoding.EncodeToString(key.Seed()))); err != nil {
		return err
	}
	if err = save(public, []byte(pin)); err != nil {
		_ = os.Remove(private)
		return err
	}
	fmt.Println(pin)
	return nil
}
func sign(private, out string, paths []string) error {
	info, err := os.Lstat(private)
	if err != nil {
		return err
	}
	if !info.Mode().IsRegular() || info.Size() > 128 {
		return errors.New("expected private seed file")
	}
	data, err := os.ReadFile(private)
	if err != nil {
		return err
	}
	seed, err := base64.StdEncoding.Strict().DecodeString(strings.TrimSpace(string(data)))
	if err != nil || len(seed) != ed25519.SeedSize {
		return errors.New("invalid private seed")
	}
	raw, err := releaseupdate.Sign(ed25519.NewKeyFromSeed(seed), paths)
	if err != nil {
		return err
	}
	return save(out, raw)
}
