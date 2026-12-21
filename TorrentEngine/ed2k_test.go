package main

import (
	"bytes"
	"encoding/json"
	"fmt"
	"os"
	"path/filepath"
	"testing"
	"time"

	ed "github.com/monkeyWie/goed2k"
	"github.com/monkeyWie/goed2k/protocol"
)

func TestED2KFileLinks(t *testing.T) {
	for _, name := range []string{"..", "%2E%2E%2Foutside", "%5Cpath", "%00", ""} {
		state, _ := parseED2K("ed2k://|file|" + name + "|32|0123456789ABCDEF0123456789ABCDEF|/")
		if state.Error == "" {
			t.Fatalf("accepted unsafe name %q", name)
		}
	}
	for _, link := range []string{"ed2k://|server|example.org|1234|/", "ed2k://|file|bad|1|invalid|/", "ed2k://|file|bad|-1|0123456789ABCDEF0123456789ABCDEF|/"} {
		if state, _ := parseED2K(link); state.Error == "" {
			t.Fatal(link)
		}
	}
}

func TestED2KLocalDownload(t *testing.T) {
	check := func(err error) {
		t.Helper()
		if err != nil {
			t.Fatal(err)
		}
	}
	payload := bytes.Repeat([]byte("EasySearch"), 40000)
	hash, err := protocol.HashFromData(payload)
	check(err)
	dir := t.TempDir()
	check(os.Mkdir(filepath.Join(dir, "files"), 0700))
	source, err := os.CreateTemp(t.TempDir(), "source")
	check(err)
	defer source.Close()
	_, err = source.Write(payload)
	check(err)
	settings := ed.NewSettings()
	settings.ListenPort = 0
	seed := ed.NewSession(settings)
	check(seed.Listen())
	defer seed.CloseListener()
	defer seed.DisconnectFrom()
	_, err = seed.AddTransferWithHandler(hash, int64(len(payload)), edFile{source})
	check(err)
	seed.LookupTransfer(hash).WeHave(0)
	peer, err := protocol.EndpointFromString("127.0.0.1", seed.GetListenPort())
	check(err)
	data, err := json.Marshal(protocol.TransferResumeData{Pieces: protocol.NewBitField(1), Peers: []protocol.Endpoint{peer}})
	check(err)
	check(os.WriteFile(filepath.Join(dir, "ed2k.json"), data, 0600))
	original := edServers
	edServers = nil
	defer func() { edServers = original }()
	defer stop(dir)
	link := fmt.Sprintf("ED2K://|file|%%E6%%B5%%8B%%E8%%AF%%95+1.bin|%d|%s|/", len(payload), hash.String())
	resumed := false
	for deadline := time.Now().Add(20 * time.Second); time.Now().Before(deadline); {
		state := update(dir, link)
		if state.Error != "" {
			t.Fatal(state)
		}
		if !resumed && state.Received > 0 && state.Received < state.Total {
			stop(dir)
			resumed = true
			continue
		}
		if state.Complete {
			got, err := os.ReadFile(filepath.Join(dir, "files", "测试+1.bin"))
			check(err)
			if !bytes.Equal(got, payload) {
				t.Fatal("file mismatch")
			}
			return
		}
		ed.UpdateCachedTime()
		seed.SecondTick(ed.CurrentTime(), 50)
		time.Sleep(50 * time.Millisecond)
	}
	t.Fatal("eD2k transfer timed out")
}
