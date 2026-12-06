#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
python verification/test_fixed_model.py
python scripts/generate_vectors.py
python model/fixed_fft.py 'original/EE200 Summer project/cat_gray.jpg' 'original/EE200 Summer project/dog_gray.jpg'
