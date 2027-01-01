#!/bin/bash
set -e

# run_suite.sh - Master automated test runner for BENDR Final Cut Pro 8-plugin suite

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

echo "=================================================="
echo "🧪 BENDR Final Cut Pro Automated Test Suite (8 Core)"
echo "=================================================="
echo "Target: $ROOT_DIR"
echo ""

cd "$ROOT_DIR"

# Step 1: Compile & Link All 8 Metal Shaders with Apple MetalToolchain
echo "--- 1. Apple Metal Shader Compilation & Metallib Link ---"
bash "$SCRIPT_DIR/verify_metal.sh"
echo ""

# Step 2: Validate Real Swift <-> Metal Parameter Struct ABI
echo "--- 2. Parameter Struct Memory Alignment & ABI Test ---"
swift "$SCRIPT_DIR/test_struct_alignments.swift"
echo ""

# Step 3: Run Headless GPU Compute Tests (All 8 Core Shaders + v39 Functional Checks)
echo "--- 3. Live Metal GPU Compute & Pipeline Execution Test ---"
swiftc -O "$SCRIPT_DIR/headless_render_test.swift" -o /tmp/bendr_headless_test
/tmp/bendr_headless_test
rm -f /tmp/bendr_headless_test
echo ""

# Step 4: Run 1080p Visual Snapshot Verification
echo "--- 4. 1080p Visual Snapshot & Functional Verification ---"
swiftc -O "$SCRIPT_DIR/render_snapshots.swift" -o /tmp/bendr_snapshots_test
/tmp/bendr_snapshots_test
rm -f /tmp/bendr_snapshots_test
echo ""

# Step 5: Generate Motion Templates
echo "--- 5. Final Cut Pro Motion Template Generator ---"
python3 "$SCRIPT_DIR/make_templates.py" "$@"
echo ""

echo "=================================================="
echo "🎉 ALL BENDR AUTOMATED TESTS PASSED (8/8 CORE PLUGINS OK)!"
echo "=================================================="
