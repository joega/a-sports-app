//go:build unix

package main

import "os"

// Remove the directory entry before any audio is written. The kernel
// reclaims the file on last close even if the player crashes.
func createRewindFile(dir string) (*os.File, error) {
	f, err := os.CreateTemp(dir, "a-sports-rewind-*")
	if err != nil {
		return nil, err
	}
	if err = os.Remove(f.Name()); err != nil {
		f.Close()
		return nil, err
	}
	return f, nil
}
