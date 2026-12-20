package recording

import (
	"golang.org/x/sys/windows"
	"os"
)

func privateMetadataDirectory(root *os.Root, _ os.FileInfo) bool {
	f, err := root.Open(".")
	if err != nil {
		return false
	}
	defer f.Close()
	return checkWindowsHandle(windows.Handle(f.Fd()), true, true) == nil
}
func createBackupDir(base *os.Root) error {
	f, err := createPrivateAt(base, "metadata-backups", true)
	if err != nil {
		return err
	}
	return f.Close()
}
