# 整句重排（chinese-ime-lm）

用 `metasequoiaime/chinese-ime-lm` 的 `pinyin-ime-reranker-4M`（水杉输入法那套）给整句候选重排。
权重和推理 crate 都是 Apache-2.0，crate 依赖只有 serde/serde_json/thiserror，和 core 现在的依赖不冲突。

模型**不随安装包分发**，要自己下载：

```sh
curl -sSL -o sentence-model.safetensors \
  https://huggingface.co/msime/pinyin-ime-reranker-4M/resolve/main/sentence-model.safetensors
shasum -a 256 sentence-model.safetensors
# 86ac529510cb3b4968a5e6ade83ec8080f5b34a0a681e75c362accbbd387d1c1
```

## 怎么接的

- `core/src/rerank.rs` 只是 `chinese-ime-lm` 的薄包装，状态（上次算过的前缀）跨按键保留。
- `Engine::load_rerank(path)` 装上以后，`query_once` 把束搜索分数最高的 `rerank_top`（默认 8）条
  整句交给模型挑一条提到最前（`promote_candidate`：重排 + 抬分，后面再按分数合并排序也不会掉下去）。
- 装了重排模型就不再跑 NNLM（`nnlm_rerank`）；两个都装上只会有两个字级模型互相打架。
- 纠错和末尾补全出来的路径**不交给重排**：模型只看句子顺不顺，看不出这几个字母是不是用户打错的。
  不排除时实测「纠错路径占 top1」从 28/3000 涨到 130/3000。
- 首选如果是「一个词、无纠错、无补全」的词典精确命中，不动它（crate 的门控，实测会掉 14 个点）。
- `rerank_margin`（默认 0.2）：模型分要高出首选这么多才换。0 是有分差就换，实测会掉分。

## 实测（2026-11-29，本机 M2 / 16 GB、release，雾凇词库 + words.lm）

Tatoeba 留出 3000 句：`tools/make_corpus_eval.py --tatoeba cmn_sentences.tsv.bz2 --split train:3000 test:3000`，
`words.lm` 只用 LCCC + 维基训练，不含 Tatoeba。

| 用例 | 不重排 | 重排（margin 0.2） |
|---|---|---|
| Tatoeba 训练侧 3000 句 top1 | 62.2% | 63.8% |
| Tatoeba 留出 3000 句 top1 / top3 | 62.7% / 70.2% | **63.5%** / **71.9%** |
| 手写日常句 138 句 top1 / top3 | 89.1% / 93.5% | **91.3%** / **94.9%** |
| 留出 3000 句学一遍以后 top1 | 88.5% | 88.6% |
| 日常 138 句学一遍以后 top1 | 99.3% | 99.3% |

逐句配对（留出 3000 句）：修好 146、弄坏 122、净 +24（0.8pp）。两边翻转 268 句换 24 句净收益，
McNemar p≈0.14，**不显著**——和上游 `docs/measurements.md` 的结论一致：没有上文时，几个打分器之间的
名次差距落在噪声里。手写日常句 +3 句同样说明不了显著性。

逐键延迟（300 条用例、7830 次按键，`mytype-bench --typing`）：

| | 平均 | p50 | p95 | p99 | 最慢 |
|---|---|---|---|---|---|
| words.lm | 3.10 ms | 2.68 | 7.59 | 10.31 | 13.65 |
| + 重排 | 3.91 ms | 3.47 | 9.28 | 12.25 | 18.97 |

模型载入约 8 ms（4.5 MB）。自学习不受影响：学一遍以后两边几乎相同（88.5% vs 88.6%），
说明重排不会把学到的词压下去。

## 结论

能接、代价小（+0.8 ms 平均、+1.7 ms p95），但没有上下文时收益在噪声里；
真正值得再测的是**带上文**的用例（`mytype-eval` 的第三列），那是上游文档里 4.25M 唯一的弱项、
也是 MyType 现在最薄的地方。当前默认不装模型，`--rerank <file>` 才启用。

重排模型的语料署名（C4 ODC-BY、LCCC MIT）写在权重文件的 `__metadata__` 里；
真要随包分发，`NOTICE`、`DATA-SOURCE.txt` 和 pkg 里都要带上这句。
