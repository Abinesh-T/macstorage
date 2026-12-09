# Homebrew formula for macstorage.
#
# This file belongs in a tap repository named `homebrew-tap`:
#
#   github.com/abinesh-t/homebrew-tap/Formula/macstorage.rb
#
# It is kept here so the formula is versioned alongside the script.
# On each release, update `url` and `sha256`:
#
#   shasum -a 256 <(curl -fsSL https://github.com/abinesh-t/macstorage/archive/refs/tags/v1.0.0.tar.gz)
#
class Macstorage < Formula
  desc "Reclaim disk space on macOS - one auditable script, dry run by default"
  homepage "https://github.com/abinesh-t/macstorage"
  url "https://github.com/abinesh-t/macstorage/archive/refs/tags/v1.0.0.tar.gz"
  sha256 "REPLACE_WITH_RELEASE_TARBALL_SHA256"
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
    assert_predicate testpath/".Trash/junk", :exist?
  end
end
