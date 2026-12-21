package main

import "C"
import (
	"bytes"
	"encoding/json"
	"log/slog"
	"os"
	"path/filepath"
	"strings"
	"sync/atomic"
	"time"

	"github.com/anacrolix/torrent"
	"github.com/anacrolix/torrent/storage"
)

func main() {}

type session struct {
	client      *torrent.Client
	files       storage.ClientImplCloser
	task        *torrent.Torrent
	started     bool
	writeFailed atomic.Bool
	meter       rateMeter
}

// All calls from Swift are serialized by the download actor.
var active = make(map[string]*session)

func (s *session) close() {
	s.client.Close()
	s.files.Close()
}

type snapshot struct {
	Name     string
	Hash     string
	Total    int64
	Received int64
	Peers    int
	Sources  int
	Seeds    int
	Down     int64
	Up       int64
	Checking bool
	Complete bool
	Error    string
}

func start(dir, magnet string) (*session, string) {
	cfg := torrent.NewDefaultClientConfig()
	cfg.ListenPort = 0
	cfg.NoDefaultPortForwarding = true
	cfg.DisableWebtorrent = true
	cfg.DisableWebseeds = true
	cfg.Slogger = slog.New(slog.DiscardHandler)
	cfg.EstablishedConnsPerTorrent = 30
	// Recheck local pieces on resume. Keep database and checkpoint files out of exports.
	files := storage.NewFileOpts(storage.NewFileClientOpts{
		ClientBaseDir:   filepath.Join(dir, "files"),
		DisableMmap:     true,
		PieceCompletion: storage.NewMapPieceCompletion(),
	})
	cfg.DefaultStorage = files
	client, err := torrent.NewClient(cfg)
	if err != nil {
		files.Close()
		return nil, "无法启动 BT 网络，请检查网络后重试"
	}
	s := &session{client: client, files: files}
	path := filepath.Join(dir, "source.torrent")
	if _, statErr := os.Stat(path); statErr == nil {
		s.task, err = client.AddTorrentFromFile(path)
	} else {
		s.task, err = client.AddMagnet(magnet)
	}
	if err != nil {
		s.close()
		return nil, "无法读取磁力链接或种子文件"
	}
	s.task.SetOnWriteChunkError(func(error) { s.writeFailed.Store(true) })
	return s, ""
}

func update(dir, magnet string) snapshot {
	if strings.HasPrefix(strings.ToLower(magnet), "ed2k://") {
		return updateED2K(dir, magnet)
	}
	s := active[dir]
	if s == nil {
		var message string
		s, message = start(dir, magnet)
		if s == nil {
			return snapshot{Error: message}
		}
		active[dir] = s
	}
	t := s.task
	stats := t.Stats()
	result := snapshot{Name: t.Name(), Hash: t.InfoHash().HexString(), Peers: stats.ActivePeers,
		Sources: stats.TotalPeers, Seeds: stats.ConnectedSeeders, Checking: stats.PiecesHashing+stats.PiecesQueuedForHash > 0}
	s.meter.sample(&result, time.Now(), stats.BytesReadUsefulData.Int64(), stats.BytesWrittenData.Int64())
	if s.writeFailed.Load() {
		result.Error = "写入失败，请检查剩余空间后重试"
	} else if t.Info() != nil {
		if !s.started {
			if magnet != "" {
				// Cache resolved metadata so resuming doesn't require a new metadata peer.
				var data bytes.Buffer
				mi := t.Metainfo()
				tmp := filepath.Join(dir, "source.tmp")
				if mi.Write(&data) == nil && os.WriteFile(tmp, data.Bytes(), 0600) == nil {
					os.Rename(tmp, filepath.Join(dir, "source.torrent"))
				}
			}
			t.DownloadAll()
			s.started = true
		}
		result.Total = t.Length()
		result.Received = t.BytesCompleted()
		result.Complete = t.Complete().Bool()
	}
	if result.Complete || result.Error != "" {
		stop(dir)
	}
	return result
}

func stop(dir string) {
	if job := edJobs[dir]; job != nil {
		job.stop()
		delete(edJobs, dir)
	}
	if s := active[dir]; s != nil {
		s.close()
		delete(active, dir)
	}
}

//export ESBTUpdate
func ESBTUpdate(path, magnet *C.char) *C.char {
	data, _ := json.Marshal(update(C.GoString(path), C.GoString(magnet)))
	return C.CString(string(data))
}

//export ESBTStop
func ESBTStop(path *C.char) { stop(C.GoString(path)) }

// Use elapsed time and payload counters so verifying existing pieces never counts as a download.
type rateSample struct {
	at       time.Time
	down, up int64
}
type rateMeter struct{ samples []rateSample }

func (m *rateMeter) sample(state *snapshot, now time.Time, down, up int64) {
	for len(m.samples) > 0 && now.Sub(m.samples[0].at) > 5*time.Second {
		m.samples = m.samples[1:]
	}
	state.Down, state.Up = 0, 0
	if len(m.samples) > 0 {
		first := m.samples[0]
		elapsed := now.Sub(first.at).Seconds()
		if elapsed > 0 {
			state.Down = int64(float64(max(0, down-first.down)) / elapsed)
			state.Up = int64(float64(max(0, up-first.up)) / elapsed)
		}
	}
	m.samples = append(m.samples, rateSample{now, down, up})
}
