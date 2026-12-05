# NPU

The AI accelerator of the CIX P1 (Arm China ZHOUYI): driver, compiler and runtimes from this overlay. Part of the system for this board, after the [kernel](system-kernel.md) ([system.md §7](system.md#7-npu)).

## Install

**The packages are experimental:** they install and load, but no real model has been run with them yet.

```bash
cat > /etc/portage/package.accept_keywords/npu <<'EOT'
sci-ml/cix-npu-driver ~arm64
sci-ml/cix-npu-toolchain-bin ~arm64
sci-ml/tinygrad-zhouyi ~arm64
sci-ml/compass-npu-umd ~arm64
sci-ml/cix-npu-venv ~arm64
sci-ml/cix-noe-bin ~arm64
sci-ml/cix-npu-onnxruntime-bin ~arm64
EOT

cat > /etc/portage/package.license/npu <<'EOT'
sci-ml/cix-npu-toolchain-bin all-rights-reserved   # CIX states no licence
sci-ml/cix-noe-bin all-rights-reserved
sci-ml/cix-npu-onnxruntime-bin all-rights-reserved
EOT

# driver, tinygrad with the ZHOUYI backend, Arm China's libaipudrv, CIX's libnoe and ONNX Runtime
emerge --ask --verbose sci-ml/cix-npu-driver sci-ml/cix-npu-toolchain-bin sci-ml/tinygrad-zhouyi \
  sci-ml/compass-npu-umd sci-ml/cix-noe-bin sci-ml/cix-npu-onnxruntime-bin
```
