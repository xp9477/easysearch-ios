package main

import (
	"context"
	"encoding/json"
	"io"
	"net"
	"net/url"
	"os"
	"path/filepath"
	"slices"
	"strconv"
	"strings"
	"sync"
	"sync/atomic"
	"time"
	"unicode"
	"unicode/utf8"

	ed "github.com/monkeyWie/goed2k"
	"github.com/monkeyWie/goed2k/protocol"
)

// Bootstrap addresses from https://upd.emule-security.org/server.met
var edServers = []string{
	"176.123.5.89:4725", "176.125.242.230:5555", "85.17.116.222:6082",
	"91.208.162.87:4232", "176.116.0.51:6555", "85.121.5.137:4232",
}

type edJob struct {
	mu      sync.Mutex
	file    *os.File
	cancel  context.CancelFunc
	current atomic.Value
}

var edJobs = map[string]*edJob{}

func parseED2K(link string) (snapshot, protocol.Hash) {
	invalid := snapshot{Error: "请输入有效的 ed2k://|file| 文件链接"}
	parts := strings.Split(link, "|")
	if len(parts) < 6 || !strings.EqualFold(parts[0], "ed2k://") || !strings.EqualFold(parts[1], "file") || parts[len(parts)-1] != "/" {
		return invalid, protocol.Invalid
	}
	name, err := url.PathUnescape(parts[2])
	if err != nil || !utf8.ValidString(name) || len(name) > 255 || strings.TrimSpace(name) == "" || name == "." || name == ".." || strings.ContainsAny(name, "/\\") || strings.IndexFunc(name, unicode.IsControl) >= 0 {
		return invalid, protocol.Invalid
	}
	size, err := strconv.ParseInt(parts[3], 10, 64)
	if err != nil || size <= 0 || size > 65535*ed.PieceSize {
		return invalid, protocol.Invalid
	}
	hash, err := protocol.HashFromString(parts[4])
	if err != nil || hash == protocol.Invalid {
		return invalid, protocol.Invalid
	}
	return snapshot{Name: name, Total: size, Hash: "ed2k:" + hash.String()}, hash
}

func updateED2K(dir, link string) snapshot {
	job := edJobs[dir]
	if job == nil {
		state, hash := parseED2K(link)
		if state.Error != "" {
			return state
		}
		ctx, cancel := context.WithCancel(context.Background())
		job = &edJob{cancel: cancel}
		job.current.Store(state)
		edJobs[dir] = job
		go job.run(ctx, dir, state, hash, edServers)
	}
	state := job.current.Load().(snapshot)
	if state.Complete || state.Error != "" {
		stop(dir)
	}
	return state
}

// A cancelled job must never reopen a deleted file during a late network callback.
type edFile struct{ target *os.File }

func (f edFile) File() *os.File    { return f.target }
func (f edFile) Path() string      { return f.target.Name() }
func (f edFile) Close() error      { return nil } // owned by run
func (f edFile) DeleteFile() error { return os.ErrPermission }

// Serialize cancellation with checkpoint writes. A blocked peer dial can outlive
// the task, so revoke file access before Swift deletes or resumes the download.
func (job *edJob) stop() {
	job.mu.Lock()
	defer job.mu.Unlock()
	job.cancel()
	if job.file != nil {
		job.file.Close()
	}
}

func (job *edJob) save(ctx context.Context, path string, resume *protocol.TransferResumeData) error {
	data, err := json.Marshal(resume)
	if err != nil {
		return err
	}
	job.mu.Lock()
	defer job.mu.Unlock()
	if ctx.Err() != nil {
		return ctx.Err()
	}
	if err := os.WriteFile(path+".tmp", data, 0600); err != nil {
		return err
	}
	return os.Rename(path+".tmp", path)
}

func (job *edJob) run(ctx context.Context, dir string, state snapshot, hash protocol.Hash, servers []string) {
	defer func() { job.current.Store(state) }()
	target := filepath.Join(dir, "files", state.Name)
	job.mu.Lock()
	if ctx.Err() != nil {
		job.mu.Unlock()
		return
	}
	file, err := os.OpenFile(target, os.O_CREATE|os.O_RDWR, 0600)
	job.file = file
	job.mu.Unlock()
	if err != nil {
		state.Error = "无法创建电驴下载文件"
		return
	}
	defer file.Close()
	checkpoint := filepath.Join(dir, "ed2k.json")
	params := ed.NewAddTransferParamsFromHandler(hash, time.Now().UnixMilli(), state.Total, edFile{file}, false)
	if data, err := os.ReadFile(checkpoint); err == nil {
		var resume protocol.TransferResumeData
		if json.Unmarshal(data, &resume) == nil && resume.Pieces.Len() == int((state.Total+ed.PieceSize-1)/ed.PieceSize) {
			params.ResumeData = &resume
		}
	}
	settings := ed.NewSettings()
	settings.ListenPort = 0
	settings.UDPPort = 0
	settings.MaxConnectionsPerSecond = 1
	session := ed.NewSession(settings)
	if session.Listen() != nil {
		state.Error = "无法启动电驴网络"
		return
	}
	defer session.CloseListener()
	defer session.DisconnectFrom()
	handle, err := session.AddTransferParams(params)
	if err != nil {
		state.Error = "无法启动电驴任务"
		return
	}
	defer handle.Pause()
	// Serialize network ticks, resume snapshots and file access on this worker.
	ticker := time.NewTicker(100 * time.Millisecond)
	defer ticker.Stop()
	last := time.Now()
	var nextSearch time.Time
	var meter rateMeter
	servers = append([]string(nil), servers...)
	for {
		select {
		case <-ctx.Done():
			return
		case now := <-ticker.C:
			if len(servers) > 0 && now.After(nextSearch) && len(session.ConnectedServerIDs()) < 2 && handle.ActiveConnections() == 0 {
				if !connectED2K(ctx, session, servers) && len(session.ConnectedServerIDs()) == 0 && (params.ResumeData == nil || len(params.ResumeData.Peers) == 0) {
					state.Error = "无法连接电驴服务器，请稍后重试"
					return
				}
				servers = append(servers[1:], servers[0])
				nextSearch = time.Now().Add(30 * time.Second)
			}
			if ctx.Err() != nil {
				return
			}
			ed.UpdateCachedTime()
			session.SecondTick(ed.CurrentTime(), now.Sub(last).Milliseconds())
			last = now
			if ctx.Err() != nil {
				return
			}
			status := handle.GetStatus()
			state.Peers = handle.ActiveConnections()
			state.Sources = status.NumPeers
			state.Checking = status.State == ed.Verifying || status.State == ed.LoadingResumeData
			if !state.Checking {
				meter.sample(&state, now, status.TotalReceived, status.Upload)
			}
			state.Received = status.TotalDone
			if status.Paused {
				state.Error = "电驴下载中断，请检查存储空间后重试"
				return
			}
			if handle.IsFinished() {
				state.Checking = true
				state.Down, state.Up = 0, 0
				job.current.Store(state)
				state.Complete = verifyED2K(ctx, file, state.Total, hash)
				if !state.Complete && ctx.Err() == nil {
					os.Remove(checkpoint)
					state.Error = "电驴文件校验失败，请重试"
				}
				return
			}
			if handle.NeedResumeDataSave() {
				if job.save(ctx, checkpoint, handle.GetResumeData()) != nil {
					state.Error = "无法保存电驴下载进度"
					return
				}
			}
			job.current.Store(state)
		}
	}
}

// The library's server handshake uses blocking TCP. Skip unreachable servers first.
func connectED2K(ctx context.Context, s *ed.Session, servers []string) bool {
	dialer := net.Dialer{Timeout: 3 * time.Second}
	for _, addr := range servers {
		if slices.Contains(s.ConnectedServerIDs(), addr) {
			continue
		}
		conn, err := dialer.DialContext(ctx, "tcp4", addr)
		if err != nil {
			continue
		}
		remote := conn.RemoteAddr().(*net.TCPAddr)
		conn.Close()
		if ctx.Err() == nil && s.ConnectTo(addr, remote) == nil {
			return true
		}
	}
	return false
}

func verifyED2K(ctx context.Context, file *os.File, size int64, want protocol.Hash) bool {
	info, err := file.Stat()
	if err != nil || info.Size() != size {
		return false
	}
	buf := make([]byte, min(size, ed.PieceSize))
	var hashes []protocol.Hash
	for offset := int64(0); offset < size; offset += ed.PieceSize {
		if ctx.Err() != nil {
			return false
		}
		piece := buf[:min(size-offset, ed.PieceSize)]
		if _, err := io.ReadFull(io.NewSectionReader(file, offset, int64(len(piece))), piece); err != nil {
			return false
		}
		sum, err := protocol.HashFromData(piece)
		if err != nil {
			return false
		}
		hashes = append(hashes, sum)
	}
	if protocol.HashFromHashSet(hashes) == want {
		return true
	}
	return size%ed.PieceSize == 0 && protocol.HashFromHashSet(append(hashes, protocol.Terminal)) == want
}
