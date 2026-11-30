//! 整句候选重排：接 `chinese-ime-lm`（水杉那套，权重 Apache-2.0）。
//!
//! 模型不解码拼音，只在引擎已经拼出的几条整句里挑一条更通顺的，提到最前。
//! 它和 [`crate::nnlm`] 是同一个位置的两个选择（那个是微信输入法的字级模型，
//! 不随 MyType 分发）；同时装两个只会有两个模型互相打架，所以有重排模型时不用 NNLM。
//!
//! 两条门控跟着 crate 走（它们写在代码里，不是调用方自己记得）：
//!
//! - 引擎首选如果是「对整个输入词库精确命中」，不动它——那样的候选带着语料词频，
//!   字级模型没有这个信息。MyType 里对应「一个词、无纠错、无补全」的路径。
//! - 只比较覆盖整个输入的候选，分数按字平均。

use std::path::Path;
use std::sync::{Arc, Mutex};

use anyhow::{Context, Result};
use chinese_ime_lm::{Reranker, SentenceModel};

/// 一个加载好的重排模型。内部状态（上一次算过的前缀）跨按键保留，见 [`Reranker`]。
pub struct RerankModel {
    model: Arc<SentenceModel>,
    reranker: Mutex<Reranker>,
}

impl RerankModel {
    pub fn load<P: AsRef<Path>>(path: P) -> Result<Self> {
        let path = path.as_ref();
        let bytes =
            std::fs::read(path).with_context(|| format!("读取重排模型失败: {}", path.display()))?;
        let model = SentenceModel::load(&bytes)
            .map_err(|e| anyhow::anyhow!("解析重排模型失败: {}: {e}", path.display()))?;
        let model = Arc::new(model);
        Ok(Self {
            reranker: Mutex::new(Reranker::new(model.clone())),
            model,
        })
    }

    /// 模型文件里写的语料署名（C4 ODC-BY、LCCC MIT），再分发时要保留。
    pub fn attribution(&self) -> &str {
        self.model.attribution()
    }

    /// 应该提到最前的那条候选下标，`None` 表示不动。
    ///
    /// `dictionary_hit[i]` 是「第 i 条是对整个输入的可信词典命中」——
    /// 输入被纠错过、或者末尾靠补全换来的命中都算不可信。
    pub fn best(
        &self,
        context: &str,
        texts: &[&str],
        dictionary_hit: &[bool],
        margin: f32,
    ) -> Option<usize> {
        let mut reranker = self.reranker.lock().ok()?;
        let scores = reranker.log_probabilities(context, texts);
        let mut pick = 0usize;
        for (i, s) in scores.iter().enumerate() {
            if *s > scores[pick] {
                pick = i;
            }
        }
        if pick == 0 {
            return None;
        }
        if dictionary_hit.get(0).copied().unwrap_or(false) {
            return None;
        }
        if scores[pick] - scores[0] <= margin {
            return None;
        }
        Some(pick)
    }
}
