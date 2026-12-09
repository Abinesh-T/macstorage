# Homebrew cask for the MacStorage app.
#
# The tap (github.com/abinesh-t/homebrew-tap) serves this file from Casks/.
# This copy is the source: on each release, scripts/update-tap.sh writes it
# into the tap with `version` and `sha256` filled in. Edit it here, not there.
#
# The formula `macstorage` is the command line; this cask is the app. The app
# carries its own copy of the engine, so neither needs the other.
cask "macstorage-app" do
  version "1.1.0"
  sha256 "0000000000000000000000000000000000000000000000000000000000000000"

  url "https://github.com/abinesh-t/macstorage/releases/download/v#{version}/MacStorage-#{version}.zip"
  name "MacStorage"
  desc "Reclaim disk space with a dry run before anything is removed"
  homepage "https://github.com/abinesh-t/macstorage"

  livecheck do
    url :url
    strategy :github_latest
  end

  depends_on macos: :sonoma

  app "MacStorage.app"

  # Only the app's own state. The activity log and ~/.config/macstorage are
  # shared with the command line, so zapping the app leaves them.
  zap trash: [
    "~/Library/Preferences/io.github.abinesh-t.macstorage.plist",
    "~/Library/Saved Application State/io.github.abinesh-t.macstorage.savedState",
  ]

  caveats <<~EOS
    If macOS says it cannot verify the developer the first time you open
    MacStorage, open System Settings > Privacy & Security and click
    Open Anyway. macOS asks only once.

    The command line is a separate formula:
      brew install abinesh-t/tap/macstorage
  EOS
end
