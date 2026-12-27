cask "photoview" do
  version "1.1.2"
  sha256 "9619b0c4b002a8205323bbf36ab024b967ea570d645a1b6a97ed2c6dabffd2ab"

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
