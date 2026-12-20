//go:build !linux && !darwin && !windows

package recording

import (
	"os"
)

func privateMetadataDirectory(*os.Root, os.FileInfo) bool   { return false }
func createMetadataFile(*os.Root, string) (*os.File, error) { return nil, errPrivateStorage }
func createBackupDir(base *os.Root) error                   { return base.Mkdir("metadata-backups", 0700) }
