"""Constants shared with on-chain AESF libraries (keep in sync with Solidity)."""

# AESFFeeMath / ImpactPressure / default PoolConfig
BPS = 10_000
SKEW_PRESSURE_BLEND = (7000, 3000)  # skew, pressure weights
PRESSURE_DECAY_BPS = 8500  # ImpactPressure.DECAY_BPS
PRESSURE_MAX_ABS = 5000
EMA_ONE = 10**18

DEFAULT_BASE_FEE_E6 = 800
DEFAULT_MIN_FEE_E6 = 300
DEFAULT_MAX_FEE_E6 = 4000
DEFAULT_DISCOUNT_MUL_BPS = 7500
DEFAULT_PREMIUM_MUL_BPS = 16_000
DEFAULT_SKEW_SCALE_TICKS = 60
DEFAULT_PRESSURE_SCALE_TICKS = 30
DEFAULT_EMA_HALF_LIFE_SEC = 1800

# Parity vector with test/AESFFeeMath.t.sol test_python_parity_vector_200_tick_premium
PARITY_VECTOR = ((200, 0, 0, False), 1136)