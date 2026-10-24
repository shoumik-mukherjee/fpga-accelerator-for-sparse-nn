import numpy as np

def sparse_mac_golden(weights: np.ndarray, data: np.ndarray) -> tuple[np.int32, int]:
    """Fixed-point INT8 MAC with INT32 accumulator; also counts zero-skips."""
    assert weights.shape == data.shape, "shape mismatch"
    for name, a in (("weights", weights), ("data", data)):
        assert np.issubdtype(a.dtype, np.integer), f"{name} must be integer"
        assert a.min() >= -128 and a.max() <= 127, f"{name} out of INT8 range"

    w = weights.astype(np.int32)
    d = data.astype(np.int32)

    zero_skips = int(np.count_nonzero((w == 0) | (d == 0)))
    mac_result = np.int32(np.sum(w * d, dtype=np.int32))
    return mac_result, zero_skips