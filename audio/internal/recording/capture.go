package recording

import (
	"errors"
	"time"
)

// captureBitsPerSecond is the nominal bitrate for new VBR recordings.
const captureBitsPerSecond = 24_000

var errCaptureStopTimeout = errors.New("capture: encoder did not stop gracefully")
var errCaptureReaderTimeout = errors.New("capture: stream reader did not stop gracefully")
var errCaptureEncoderFailed = errors.New("capture: encoder exited unsuccessfully")

type CaptureOptions struct {
	URL, Path string
	End       time.Time
	StopGrace time.Duration
}
type CaptureResult struct {
	AudioSHA256     string
	Bytes           int64
	DurationSeconds float64
	// Stream-reader lifetime, excluding encoder drain and later probing. These
	// are local process times, not timestamps of the broadcaster's programme.
	StartedAt, EndedAt time.Time
	Err                error
}
