class Agenc < Formula
  desc "Daemon-backed, terminal-native coding agent"
  homepage "https://github.com/tetsuo-ai/agenc-core"
  arch = Hardware::CPU.arm? ? "arm64" : "x64"
  url "https://github.com/tetsuo-ai/agenc-releases/releases/download/agenc-v0.19.39/agenc-runtime-0.19.39-darwin-#{arch}-node26-abi147.tar.gz"
  version "0.19.39"
  arm64_sha256 = "6c257c9ed85de891cab250e04214628640bed6f2ff8503cf96c0281302b3b9b6"
  x64_sha256 = "b84e3150c4e2afc40c5d7bef1778413b9661076ad259c7334889f02a1a01944c"
  sha256 Hardware::CPU.arm? ? arm64_sha256 : x64_sha256
  license "MIT"

  # The runtime artifact includes its own reviewed Node executable and its own
  # ripgrep. Homebrew's ripgrep serves the shell commands an agent writes. It has
  # no ready build for Intel Macs any more, where it would be compiled for hours.
  depends_on macos: :ventura

  on_arm do
    depends_on "ripgrep"
  end

  def install
    odie "AgenC requires macOS 13.5 or newer." if MacOS.full_version < "13.5"
    (libexec/"node_modules").install buildpath.children

    node_bin = libexec/"node_modules/.agenc-node/bin/node"
    runtime_bin = libexec/"node_modules/@tetsuo-ai/runtime/bin/agenc"
    odie "runtime artifact is missing private Node" unless node_bin.executable?
    odie "runtime artifact is missing AgenC" unless runtime_bin.file?

    (bin/"agenc").write <<~SH
      #!/bin/sh
      if [ -z "${AGENC_HOME:-}" ]; then
        export AGENC_HOME="${HOME}/.agenc"
      fi
      # Homebrew owns upgrades (brew upgrade agenc); keep the in-app update prompt off.
      if [ -z "${DISABLE_AUTOUPDATER:-}" ]; then
        export DISABLE_AUTOUPDATER=1
      fi
      if [ -n "${PATH:-}" ]; then
        export PATH="#{node_bin.dirname}:$PATH"
      else
        export PATH="#{node_bin.dirname}"
      fi
      case " ${NODE_OPTIONS:-} " in
        *heapsnapshot-near-heap-limit*)
          exec "#{node_bin}" "#{runtime_bin}" "$@"
          ;;
        *)
          mkdir -p "${AGENC_HOME}/oom-snapshots" 2>/dev/null || :
          exec "#{node_bin}" --heapsnapshot-near-heap-limit=1 \
            --diagnostic-dir="${AGENC_HOME}/oom-snapshots" "#{runtime_bin}" "$@"
          ;;
      esac
    SH
  end

  service do
    run [opt_bin/"agenc", "daemon", "start", "--foreground"]
    keep_alive true
    process_type :interactive
    working_dir Dir.home
    log_path var/"log/agenc.log"
    error_log_path var/"log/agenc.error.log"
  end

  def caveats
    <<~EOS
      Start the daemon as a user service:
        brew services start agenc
      Guided setup:
        agenc onboard
      Security posture:
        agenc security audit

      Homebrew upgrades the complete AgenC + private Node runtime together.
      Use `brew upgrade agenc`, not `agenc update`, for this installation.
    EOS
  end

  test do
    assert_match version.to_s, shell_output("#{bin}/agenc --version")
  end
end
