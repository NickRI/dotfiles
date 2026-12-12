# Opt-in environment variables from enruben/qwen4-vulkan-880m serve.sh.
#
# These gate the Vulkan fusions, sparse prefill/verify, indexer and MTP tuning
# that the patches add. Without them most of the long-context prefill gain is
# lost, so they are passed to the qwen4 llama-server command as an `env` prefix.
[
  # NOTE: we run the fork's prefill-side optimizations with the native MTP head
  # at --spec-draft-n-max 2 (NOT the fork's CodeMTP shard / n-max 5), because a
  # deeper draft was slower on our Qwen4 workload. With the default
  # --spec-draft-p-min 0 this P_MIN_FROM knob is inert; it is kept to match the
  # fork's env set and would matter only if a p-min is added later.
  "LLAMA_SPEC_P_MIN_FROM=1"
  # Expert lists for the MUL_MAT_ID mat-vec of 2-4 tokens.
  "GGML_VK_MMV_ID_LIST_MAX_N=8"
  # One MTP hnorm over all streams, as the CodeMTP head was trained.
  "LLAMA_MTP_HNORM_GLOBAL=1"
  # Expert matmuls of the 3-token MTP verify: one dispatch per token (k=512).
  "GGML_VK_MMV_ID_DEDUP_N3_MIN_K=1024"
  # 4 GiB Vulkan sub-allocation blocks.
  "GGML_VK_SUBALLOCATION_BLOCK_SIZE=4294967296"
  # Sparse attention in prefill past 8K: read only the indexer-selected KV.
  "GGML_VK_FA_SPARSE_PREFILL=8192"
  # Four prefill tokens share one sparse gather.
  "GGML_VK_FA_SPARSE_TILE=4"
  # The indexer scores the pooled keys in place.
  "LLAMA_QSA_INDEXER_ROWS=1"
  # MTP verify: the 2-4 tokens share one sparse attention gather.
  "GGML_VK_FA_SPARSE_VERIFY=1"
  # Pooled keys sit in rotated cache rows (spread over DRAM channels).
  "LLAMA_QSA_REP_ROTATE=1"
  # Lightning indexer CL tuning.
  "GGML_VK_LI_CL=2"
  # A prefill batch with no output rows only fills the MTP layer caches.
  "LLAMA_MTP_KV_ONLY=1"
  # The PLE conv runs as one dilated SSM_CONV in f32.
  "LLAMA_PLE_CONV_SSM=1"
  # The GDN conv reads its state window in place (no CONCAT copy).
  "GGML_VK_CONV_CAT=1"
  # Sparse prefill builds its token list from the indexer picks (no QSA mask).
  "GGML_VK_FA_SPARSE_LIST=1"
]
