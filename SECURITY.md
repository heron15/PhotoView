# Security

## Report a problem

If you find a way PhotoView could harm someone's Mac, photos or privacy, please report it privately, not in a public issue:

1. Open the [Security page](https://github.com/heron15/PhotoView/security) of this project.
2. Choose **Report a vulnerability** and describe what you found.

Only the developer can read the report. Please add your macOS version, the PhotoView version, and the steps that lead to the problem.

Ordinary bugs that put nothing at risk belong in the [issues](https://github.com/heron15/PhotoView/issues).

## Which version is fixed

Fixes go into the next version. Older versions are not changed, so please check that the problem is still there in the [latest version](https://github.com/heron15/PhotoView/releases/latest).

## What matters most

- A photo file that makes PhotoView crash in a way that could run code.
- A way to make PhotoView overwrite or permanently delete a photo. Edits and deletions must always leave the original in the Trash.
- Hidden or cropped parts, or a removed location, that can still be read from a saved or exported photo.
- A way to make PhotoView install an update that the developer did not sign.
- Anything that sends photos or their details to somewhere else. PhotoView only asks GitHub for new versions.

## Check a download

Download PhotoView only from the [releases of this project](https://github.com/heron15/PhotoView/releases). GitHub shows the SHA-256 of each file there; compare it with `shasum -a 256 PhotoView.dmg`.
