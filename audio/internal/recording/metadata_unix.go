//go:build linux || darwin

package recording

import (
	"os"
	"syscall"
)

func privateMetadataDirectory(_ *os.Root, opened os.FileInfo) bool {
	stat, ok := opened.Sys().(*syscall.Stat_t)
	return ok && stat.Uid == uint32(os.Getuid()) && opened.Mode().Perm() == 0700
}
func createMetadataFile(root *os.Root, name string) (*os.File, error) {
	return root.OpenFile(name, os.O_WRONLY|os.O_CREATE|os.O_EXCL|syscall.O_NOFOLLOW, 0600)
}
func createBackupDir(base *os.Root) error { return base.Mkdir("metadata-backups", 0700) }
