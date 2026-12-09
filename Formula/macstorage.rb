# Homebrew formula for the macstorage command line.
#
# The tap (github.com/abinesh-t/homebrew-tap) serves this file from Formula/.
# This copy is the source: on each release, scripts/update-tap.sh writes it
# into the tap with `url` and `sha256` filled in. Edit it here, not there.
#
# The app is the cask `macstorage-app`, in Casks/.
#
class Macstorage < Formula
  desc "Reclaim disk space on macOS with a dry run by default"
  homepage "https://github.com/abinesh-t/macstorage"
  url "https://github.com/abinesh-t/macstorage/archive/refs/tags/v1.1.0.tar.gz"
  sha256 "0000000000000000000000000000000000000000000000000000000000000000"
  license "GPL-3.0-or-later"
  head "https://github.com/abinesh-t/macstorage.git", branch: "main"

  depends_on :macos

  def install
    # The sources are split into modules; this assembles the single file.
    system "bash", "scripts/build.sh"
    bin.install "dist/macstorage"
    doc.install "README.md", "CHANGELOG.md", "docs/SAFETY.md"
  end

  def caveats
    <<~EOS
      macstorage never deletes anything without --apply.

        macstorage           see what's reclaimable, change nothing
        macstorage --pick    choose item by item
        macstorage --help    all options

      Read the safety model first:
        #{doc}/SAFETY.md

      Prefer a window? The Mac app is a cask:
        brew install --cask abinesh-t/tap/macstorage-app
    EOS
  end

  test do
    assert_match "macstorage", shell_output("#{bin}/macstorage --version")
    assert_match "THE SHORT VERSION", shell_output("#{bin}/macstorage --help")

    # Point HOME at the test sandbox. Without this, `brew test` would run a
    # full `du` sweep of the user's real home directory - slow, and rude.
    ENV["HOME"] = testpath
    (testpath/".Trash").mkpath
    (testpath/".Trash/junk").write("x" * 1024)

    out = shell_output("#{bin}/macstorage --no-report")
    assert_match "dry run", out
    # the defining guarantee: a bare run must not delete anything
    assert_path_exists testpath/".Trash/junk"
  end
end
