cask "photoview" do
  version "1.1.1"
  sha256 "8d871748cc7531f03c88b28c58d744ede6c7c0b34ef8e1963f3faf25014a5920"

  url "https://github.com/heron15/PhotoView/releases/download/v#{version}/PhotoView.dmg"
  name "PhotoView"
  desc "Photo viewer and editor that browses folders with the arrow keys"
  homepage "https://github.com/heron15/PhotoView"

  livecheck do
    url :url
    strategy :github_latest
  end

  auto_updates true
  depends_on arch: :arm64
  depends_on macos: :sequoia

  app "PhotoView.app"

  uninstall quit: "local.photoview.app"

  zap trash: [
    "~/Library/Preferences/local.photoview.app.plist",
    "~/Library/Saved Application State/local.photoview.app.savedState",
  ]

  caveats <<~EOS
    PhotoView is not notarized by Apple, so macOS blocks it the first time.
    Open it once, then choose Open Anyway next to PhotoView in
    System Settings > Privacy & Security.
  EOS
end
