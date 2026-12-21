package main

import (
	"bytes"
	"os"
	"path/filepath"
	"testing"
	"time"

	"github.com/anacrolix/torrent"
	"github.com/anacrolix/torrent/bencode"
	"github.com/anacrolix/torrent/metainfo"
)

func TestLocalDownload(t *testing.T) {
	source, dir := t.TempDir(), t.TempDir()
	data := bytes.Repeat([]byte("EasySearch"), 65536)
	path := filepath.Join(source, "sample.txt")
	check := func(err error) {
		t.Helper()
		if err != nil {
			t.Fatal(err)
		}
	}
	check(os.WriteFile(path, data, 0600))
	info := metainfo.Info{PieceLength: 16384}
	check(info.BuildFromFilePath(path))
	var mi metainfo.MetaInfo
	var err error
	mi.InfoBytes, err = bencode.Marshal(info)
	check(err)
	file, err := os.Create(filepath.Join(dir, "source.torrent"))
	check(err)
	check(mi.Write(file))
	check(file.Close())
	cfg := torrent.NewDefaultClientConfig()
	cfg.DataDir = source
	cfg.ListenPort = 0
	cfg.NoDHT = true
	cfg.NoDefaultPortForwarding = true
	cfg.Seed = true
	seed, err := torrent.NewClient(cfg)
	check(err)
	defer seed.Close()
	_, err = seed.AddTorrent(&mi)
	check(err)
	defer stop(dir)
	if status := update(dir, ""); status.Error != "" {
		t.Fatal(status)
	}
	stop(dir)
	if status := update(dir, ""); status.Error != "" {
		t.Fatal(status)
	}
	active[dir].task.AddClientPeer(seed)
	for until := time.Now().Add(20 * time.Second); time.Now().Before(until); {
		status := update(dir, "")
		if status.Error != "" {
			t.Fatal(status)
		}
		if status.Complete {
			got, err := os.ReadFile(filepath.Join(dir, "files", "sample.txt"))
			check(err)
			if !bytes.Equal(data, got) {
				t.Fatal("downloaded bytes differ")
			}
			return
		}
		time.Sleep(100 * time.Millisecond)
	}
	t.Fatal("transfer timed out")
}

func TestTransferRates(t *testing.T) {
	var meter rateMeter
	state := snapshot{Received: 102400}
	start := time.Now()
	meter.sample(&state, start, 0, 0)
	meter.sample(&state, start.Add(2*time.Second), 2048, 512)
	if state.Down != 1024 || state.Up != 256 {
		t.Fatalf("incorrect rates: %+v", state)
	}
	meter.sample(&state, start.Add(9*time.Second), 2048, 512)
	if state.Down != 0 || state.Up != 0 {
		t.Fatal("stale rates after suspension")
	}
}
