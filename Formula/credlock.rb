class Credlock < Formula
  desc "Hand secrets to one command at a time, after you see what is asked and why"
  homepage "https://github.com/cdmckay/credlock"
  url "https://github.com/cdmckay/credlock/archive/refs/tags/v0.6.0.tar.gz"
  sha256 "7848aab3618805bde9abc62a059f07ed8406f0be3085a66fa863f2d9263ba5df"
  license "GPL-3.0-or-later"
  head "https://github.com/cdmckay/credlock.git", branch: "main"

  livecheck do
    url :stable
    strategy :github_latest
  end

  depends_on "go" => :build
  depends_on :macos

  def install
    # The 1Password SDK's desktop-app sign-in and the approval window need cgo.
    ENV["CGO_ENABLED"] = "1"
    system "go", "build", *std_go_args(ldflags: "-X main.version=#{version}"), "./cmd/credlock"

    return unless OS.mac?

    # Sign with the hardened runtime. Without it macOS loads whatever
    # DYLD_INSERT_LIBRARIES names into credlock, and lets a debugger attach.
    # It keeps code out of this build's processes, not a program running as you
    # away from secrets: that can stand in for credlock instead (credlock's
    # README, Limits). Library validation stays off, because the 1Password SDK
    # loads 1Password's own library, which AgileBits signs. Homebrew re-signs a
    # binary only when it relocates it, and keeps these flags and entitlements.
    entitlements = buildpath/"cmd/credlock/credlock.entitlements"
    # Releases up to 0.5.1 don't ship the file, so write the same one.
    unless entitlements.exist?
      entitlements.write <<~XML
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <dict>
          <key>com.apple.security.cs.disable-library-validation</key>
          <true/>
        </dict>
        </plist>
      XML
    end
    system "codesign", "--force", "--sign", "-", "--options", "runtime",
           "--entitlements", entitlements, bin/"credlock"
  end

  def caveats
    <<~EOS
      credlock signs in through the 1Password desktop app. In 1Password, open
      Settings > Developer and, under "Integrate with the 1Password SDKs",
      choose "Integrate with other apps".
    EOS
  end

  test do
    assert_equal "credlock #{version}", shell_output("#{bin}/credlock version").strip
    assert_match "credlock run --account ACCOUNT --reason TEXT", shell_output("#{bin}/credlock help")

    return unless OS.mac?

    # The hardened runtime, and no entitlement beyond the one the 1Password
    # SDK needs: another, such as allow-dyld-environment-variables, would undo it.
    system "codesign", "--verify", "--strict", bin/"credlock"
    assert_match(/^CodeDirectory .*flags=0x\h+\([^)]*runtime/,
                 shell_output("codesign --display --verbose #{bin}/credlock 2>&1"))
    entitlements = shell_output("codesign --display --entitlements - --xml #{bin}/credlock 2>/dev/null")
    assert_equal({ "com.apple.security.cs.disable-library-validation" => true },
                 JSON.parse(pipe_output("plutil -convert json -o - -", entitlements)))
  end
end
