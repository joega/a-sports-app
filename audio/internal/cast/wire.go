package cast

import (
	"encoding/binary"
	"encoding/json"
	"errors"
	"io"
	"net"
	"time"

	"google.golang.org/protobuf/encoding/protowire"
)

const (
	connection = "urn:x-cast:com.google.cast.tp.connection"
	heartbeat  = "urn:x-cast:com.google.cast.tp.heartbeat"
	receiver   = "urn:x-cast:com.google.cast.receiver"
	media      = "urn:x-cast:com.google.cast.media"
	root       = "receiver-0"
	defaultApp = "CC1AD845"
)

type message struct {
	source, dest, namespace string
	body                    []byte
}

var badFrame = errors.New("invalid Cast control frame")

// Cast V2 uses a four-byte length followed by a CastMessage protobuf.
// We only send UTF-8 JSON on the standard receiver and media channels.
func send(c net.Conn, src, dst, ns string, payload any) error {
	body, err := json.Marshal(payload)
	if err != nil {
		return err
	}
	frame := make([]byte, 4, 256)
	frame = protowire.AppendVarint(protowire.AppendTag(frame, 1, protowire.VarintType), 0)
	for i, v := range []string{src, dst, ns} {
		frame = protowire.AppendString(protowire.AppendTag(frame, protowire.Number(i+2), protowire.BytesType), v)
	}
	frame = protowire.AppendVarint(protowire.AppendTag(frame, 5, protowire.VarintType), 0)
	frame = protowire.AppendBytes(protowire.AppendTag(frame, 6, protowire.BytesType), body)
	binary.BigEndian.PutUint32(frame, uint32(len(frame)-4))
	if err = c.SetWriteDeadline(time.Now().Add(time.Second)); err != nil {
		return err
	}
	_, err = c.Write(frame)
	return err
}

func read(r io.Reader) (message, error) {
	var m message
	var prefix [4]byte
	if _, err := io.ReadFull(r, prefix[:]); err != nil {
		return m, err
	}
	n := binary.BigEndian.Uint32(prefix[:])
	if n == 0 || n > 64<<10 {
		return m, badFrame
	}
	frame := make([]byte, n)
	if _, err := io.ReadFull(r, frame); err != nil {
		return m, err
	}
	for len(frame) > 0 {
		field, kind, size := protowire.ConsumeTag(frame)
		if size < 0 {
			return m, badFrame
		}
		frame = frame[size:]
		if kind != protowire.BytesType {
			size = protowire.ConsumeFieldValue(field, kind, frame)
			if size < 0 {
				return m, badFrame
			}
			frame = frame[size:]
			continue
		}
		b, used := protowire.ConsumeBytes(frame)
		if used < 0 {
			return m, badFrame
		}
		frame = frame[used:]
		switch field {
		case 2:
			m.source = string(b)
		case 3:
			m.dest = string(b)
		case 4:
			m.namespace = string(b)
		case 6:
			m.body = b
		}
	}
	return m, nil
}
