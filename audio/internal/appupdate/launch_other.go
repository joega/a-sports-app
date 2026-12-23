//go:build !linux

package appupdate

import (
	"context"
	"errors"
)

func launch(context.Context, string, string) error { return errors.New("portable installation") }
