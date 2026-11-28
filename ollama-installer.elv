#!/usr/bin/env elvish
# Ollama Linux installer for Elvish.
# Usage: sudo elvish ./ollama-installer.elv [archive.tar.zst|archive.tgz|archive.tar.gz]
# If no archive is supplied, download the standard Linux archive from ollama.com.

# Usage:
# pip install modelscope -U
# modelscope download --model=Lixiang/ollama-release --include 'ollama-linux-amd64.tar.zst' --local_dir . --revision v0.41.xx
# sudo elvish ./ollama-installer.elv ./ollama-linux-amd64.tar.zst

use path
use str

fn say {|msg| echo '>>> '$msg }
fn die {|msg| echo 'ERROR: '$msg; exit 1 }

fn user-exists {|name|
  try { id $name >/dev/null } catch e { put $false } else { put $true }
}

fn group-exists {|name|
  try { getent group $name >/dev/null } catch e { put $false } else { put $true }
}

fn main {|@args|
  if (not (eq (uname -s) 'Linux')) {
    die 'This installer supports Linux only.'
  }

  var arch = (uname -m)
  if (eq $arch 'x86_64') {
    set arch = 'amd64'
  } elif (eq $arch 'aarch64') {
    set arch = 'arm64'
  } elif (not (eq $arch 'arm64')) {
    die 'Unsupported architecture: '$arch
  }

  if (not (has-external tar)) { die 'tar is required.' }
  if (not (has-external install)) { die 'install is required.' }

  var localfile = ''
  if (> (count $args) 0) { set localfile = $args[0] }
  if (> (count $args) 1) {
    die 'Usage: sudo elvish ./ollama-installer.elv [archive.tar.zst|archive.tgz|archive.tar.gz]'
  }

  if (not (eq (id -u) '0')) {
    die 'Run this installer as root, for example: sudo elvish ./ollama-installer.elv ./ollama-linux-amd64.tar.zst'
  }

  var archive = ''
  var downloaded = $false
  if (not (eq $localfile '')) {
    if (not (path:is-regular $localfile)) { die 'Local archive not found or not a regular file: '$localfile }
    set archive = $localfile
    say 'Using local archive: '$archive
  } else {
    if (not (has-external curl)) { die 'curl is required for online download.' }
    set archive = (mktemp)
    var url = 'https://ollama.com/download/ollama-linux-'$arch'.tar.zst'
    say 'Downloading: '$url
    curl --fail --show-error --location --progress-bar -o $archive $url
    set downloaded = $true
  }

  var ext = ''
  if (str:has-suffix $archive '.tar.zst') {
    set ext = 'zst'
  } elif (str:has-suffix $archive '.tgz') {
    set ext = 'tgz'
  } elif (str:has-suffix $archive '.tar.gz') {
    set ext = 'tgz'
  } else {
    die 'Unsupported archive format. Use .tar.zst, .tgz, or .tar.gz.'
  }

  if (eq $ext 'zst') {
    if (not (has-external zstd)) {
      die 'zstd is required for .tar.zst files (Manjaro/Arch: sudo pacman -S zstd).'
    }
  }

  var installroot = '/usr/local'
  var bindir = '/usr/local/bin'
  var libdir = '/usr/local/lib/ollama'
  say 'Preparing installation directories...'
  mkdir -p $bindir
  rm -rf $libdir
  install -o 0 -g 0 -m 755 -d $libdir

  say 'Extracting archive...'
  if (eq $ext 'zst') {
    zstd -dc $archive | tar -xf - -C $installroot
  } else {
    tar -xzf $archive -C $installroot
  }

  # Official archives contain bin/ollama and lib/ollama; extraction into
  # /usr/local puts the executable directly in /usr/local/bin/ollama.
  if (path:is-regular (path:join $bindir 'ollama')) {
    chmod 755 (path:join $bindir 'ollama')
  } elif (path:is-regular '/usr/local/ollama') {
    chmod 755 '/usr/local/ollama'
    ln -sf '/usr/local/ollama' (path:join $bindir 'ollama')
  } else {
    die 'Extraction finished, but /usr/local/bin/ollama was not found.'
  }

  if (has-external systemctl) {
    if (not (user-exists 'ollama')) {
      say 'Creating ollama service user...'
      useradd -r -s /bin/false -U -m -d /usr/share/ollama ollama
    }
    if (group-exists 'render') { usermod -a -G render ollama }
    if (group-exists 'video') { usermod -a -G video ollama }

    say 'Writing systemd service...'
    var unit = (str:join '' ["[Unit]\nDescription=Ollama Service\nAfter=network-online.target\n\n[Service]\nExecStart=/usr/local/bin/ollama serve\nUser=ollama\nGroup=ollama\nRestart=always\nRestartSec=3\nEnvironment=\"PATH=" $E:PATH "\"\n\n[Install]\nWantedBy=default.target"])
    echo $unit > /etc/systemd/system/ollama.service
    systemctl daemon-reload
    systemctl enable ollama
    systemctl restart ollama
  } else {
    say 'systemd not detected; skipping service setup.'
  }

  say 'Installation complete. Run: ollama'
  say 'API endpoint: http://127.0.0.1:11434'
  if $downloaded { rm -f $archive }
}

main $@args
