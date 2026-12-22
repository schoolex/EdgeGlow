#!/bin/bash
set -eu
codesign --force --sign "${EDGEGLOW_SIGN_IDENTITY:--}" --timestamp=none "$1"
