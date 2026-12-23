package main

import (
	"context"
	"encoding/json"
	"os"
	"time"

	"github.com/joega/a-sports-app/audio/internal/appupdate"
)

// Supplied at build time. An empty pin disables all release checks.
var updatePublicKey, desktopVersion string

func updateCommand(args []string) {
	if len(args) != 3 {
		os.Exit(2)
	}
	ctx, cancel := context.WithTimeout(context.Background(), 6*time.Minute)
	defer cancel()
	result := appupdate.Run(ctx, updatePublicKey, desktopVersion, args[0], args[1], args[2])
	json.NewEncoder(os.Stdout).Encode(result)
}
