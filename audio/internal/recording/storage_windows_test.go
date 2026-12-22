package recording

import (
	"errors"
	"os"
	"path/filepath"
	"testing"
	"unsafe"

	"golang.org/x/sys/windows"
)

func TestWindowsStorageBoundaries(t *testing.T) {
	if !LocalStorageSupported() {
		t.Fatal("storage capability mismatch")
	}
	base := t.TempDir()
	if free, err := availableBytes(base); err != nil || free < 0 {
		t.Fatal(free, err)
	}
	path := filepath.Join(base, "private")
	f, err := lockFile(path, "recordings.lock")
	if err != nil {
		t.Fatal(err)
	}
	defer f.Close()
	if other, err := lockFile(path, "recordings.lock"); !errors.Is(err, ErrRecorderOwned) || other != nil {
		t.Fatal("duplicate writer", err)
	}
	if err := f.Close(); err != nil {
		t.Fatal(err)
	}
	next, err := lockFile(path, "recordings.lock")
	if err != nil {
		t.Fatal(err)
	}
	next.Close()
	if err := checkRecordingAccess(path); err != nil {
		t.Fatal(err)
	}
	index := filepath.Join(path, "index.json")
	for _, data := range []string{"one", "two"} {
		if err := replaceIndexFile(index, []byte(data)); err != nil {
			t.Fatal(err)
		}
		raw, err := readMetadataFile(index, 3)
		if err != nil || string(raw) != data {
			t.Fatal(string(raw), err)
		}
	}
	if _, err := readMetadataFile(index, 2); err == nil {
		t.Fatal("accepted oversized metadata")
	}
	if err := os.Link(index, index+".alias"); err != nil {
		t.Fatal(err)
	}
	if _, err := readMetadataFile(index, 3); err == nil {
		t.Fatal("accepted aliased metadata")
	}

	lock := filepath.Join(path, "recordings.lock")
	if err := os.Link(lock, lock+".alias"); err != nil {
		t.Fatal(err)
	}
	if f, err := lockFile(path, "recordings.lock"); err == nil {
		f.Close()
		t.Fatal("accepted aliased lock")
	}
}

func TestWindowsRejectsPublicDirectory(t *testing.T) {
	dir := filepath.Join(t.TempDir(), "public")
	sd, err := windows.SecurityDescriptorFromString("D:P(A;OICI;FA;;;WD)")
	if err != nil {
		t.Fatal(err)
	}
	path, err := windows.UTF16PtrFromString(dir)
	if err != nil {
		t.Fatal(err)
	}
	sa := windows.SecurityAttributes{SecurityDescriptor: sd}
	sa.Length = uint32(unsafe.Sizeof(sa))
	if err = windows.CreateDirectory(path, &sa); err != nil {
		t.Fatal(err)
	}
	if f, err := lockFile(dir, "recordings.lock"); err == nil {
		f.Close()
		t.Fatal("accepted public directory")
	}
	if files, err := os.ReadDir(dir); err != nil || len(files) != 0 {
		t.Fatal("modified public directory", files, err)
	}
}

func TestWindowsStorageDefaultOwner(t *testing.T) {
	account, err := windows.GetCurrentProcessToken().GetTokenUser()
	if err != nil {
		t.Fatal(err)
	}
	user := account.User.Sid
	grant := "(A;;FA;;;" + user.String() + ")"
	for _, test := range []struct {
		name, owner, rules string
		adminDefault, want bool
	}{
		{"current user", user.String(), grant, false, true},
		{"elevated user", "BA", grant + "(A;;FA;;;SY)(A;;FA;;;BA)", true, true},
		{"nondefault group", "BA", grant, false, false},
		{"different owner", "BU", grant, true, false},
		{"group alone", "BA", "(A;;FA;;;BA)", true, false},
		{"inherit only", "BA", "(A;OICIIO;FA;;;" + user.String() + ")", true, false},
		{"read only", "BA", "(A;;FR;;;" + user.String() + ")", true, false},
		{"public", "BA", grant + "(A;;FR;;;WD)", true, false},
		{"public user owned", user.String(), grant + "(A;;FR;;;WD)", false, false},
	} {
		t.Run(test.name, func(t *testing.T) {
			sd, err := windows.SecurityDescriptorFromString("O:" + test.owner + "D:P" + test.rules)
			if err != nil {
				t.Fatal(err)
			}
			owner, _, err := sd.Owner()
			if err != nil {
				t.Fatal(err)
			}
			err = checkStorageACL(sd, owner, user, test.adminDefault)
			if (err == nil) != test.want {
				t.Fatalf("expected allowed=%t, got %v", test.want, err)
			}
		})
	}
}
