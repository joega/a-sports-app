//go:build !linux

package recording

import "context"

// A nil backend reports unavailability even while the recorder is idle.
var inhibitSleep func(context.Context) (sleepLease, error)
