//! Model identity: one bucket per model, whatever label a journal holds.
//!
//! A completion is labelled with the alias active at the time ("Le Chonk"),
//! the canonical name (`mistral-large-4`), or the versioned name Vibe's
//! runtime state reports (`mistral-large-4-0-3`). Per-model views need one
//! bucket per model, so labels are resolved through Vibe's `[[models]]`
//! declarations and bucketed by canonical name: Vibe declares one entry per
//! provider, and the same model routed through the plan or the API is still
//! the same model. Unknown labels fall back to a normalized form of
//! themselves, which keeps "GLM-5.3" and "glm-5-3" together.

use crate::prices::{ModelPrice, VibeConfig};

/// Key used when no model can be attributed to a completion.
pub const UNKNOWN_KEY: &str = "unknown";

/// Grouping bucket of one model label.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ModelIdentity {
    /// Stable grouping key, shared by every spelling of the same model.
    pub key: String,
    /// Display label: Vibe's alias when the config declares the model,
    /// else the raw label the journal held.
    pub label: String,
}

/// Lowercase, hyphenated form of a label: spaces, dots, underscores and
/// runs of separators collapse into single hyphens. Returns `None` when
/// nothing alphanumeric is left.
fn normalize(raw: &str) -> Option<String> {
    let mut out = String::with_capacity(raw.len());
    for ch in raw.chars() {
        if ch.is_alphanumeric() {
            out.extend(ch.to_lowercase());
        } else if !out.is_empty() && !out.ends_with('-') {
            out.push('-');
        }
    }
    let trimmed = out.trim_matches('-');
    (!trimmed.is_empty()).then(|| trimmed.to_string())
}

fn is(key: &str, candidate: &str) -> bool {
    normalize(candidate).as_deref() == Some(key)
}

/// Declared model whose alias matches `key`. Aliases come first: Vibe
/// declares one entry per provider, sharing a canonical name.
fn by_alias<'a>(config: &'a VibeConfig, key: &str) -> Option<&'a ModelPrice> {
    config
        .models
        .iter()
        .find(|m| m.alias.as_deref().is_some_and(|alias| is(key, alias)))
}

fn by_name<'a>(config: &'a VibeConfig, key: &str) -> Option<&'a ModelPrice> {
    config.models.iter().find(|m| is(key, &m.name))
}

/// Versioned runtime names (`mistral-large-4-0-3`) resolve to their declared
/// base. Only numeric tails are stripped, so `zai-glm-5-3-flash` never falls
/// back to `zai-glm-5-3`.
fn by_version_base<'a>(config: &'a VibeConfig, key: &str) -> Option<&'a ModelPrice> {
    let mut base = key;
    while let Some((head, tail)) = base.rsplit_once('-') {
        if tail.is_empty() || !tail.bytes().all(|b| b.is_ascii_digit()) {
            break;
        }
        base = head;
        if let Some(found) = by_alias(config, base).or_else(|| by_name(config, base)) {
            return Some(found);
        }
    }
    None
}

/// Human label of a canonical model: its shortest alias that is not the
/// name itself. Vibe declares one entry per provider, and the local ones
/// alias the model to its own name, so those are skipped and "Le Chonk"
/// wins over "Le Chonk - API". Config order breaks ties.
fn display_label(config: &VibeConfig, name: &str) -> Option<String> {
    let canonical = normalize(name)?;
    // The alias tends to keep the reading spelling ("DeepSeek v4.1 Flash
    // 1017") while its normalized form equals the name: compare the raw
    // strings so a human alias still counts.
    let bare = name.to_lowercase();
    config
        .models
        .iter()
        .filter(|m| normalize(&m.name).as_deref() == Some(canonical.as_str()))
        .filter_map(|m| m.alias.clone())
        .filter(|alias| alias.to_lowercase() != bare)
        .min_by_key(|alias| alias.chars().count())
}

/// Resolve the label recorded for one completion into its model bucket.
pub fn identity(raw: Option<&str>, config: &VibeConfig) -> ModelIdentity {
    let Some(raw) = raw.map(str::trim).filter(|label| !label.is_empty()) else {
        return ModelIdentity {
            key: UNKNOWN_KEY.to_string(),
            label: String::new(),
        };
    };
    let Some(key) = normalize(raw) else {
        return ModelIdentity { key: UNKNOWN_KEY.to_string(), label: raw.to_string() };
    };
    let declared = by_alias(config, &key)
        .or_else(|| by_name(config, &key))
        .or_else(|| by_version_base(config, &key));
    let Some(price) = declared else {
        return ModelIdentity { key, label: raw.to_string() };
    };
    let name = if price.name.is_empty() {
        price.alias.clone().unwrap_or_default()
    } else {
        price.name.clone()
    };
    let label = display_label(config, &name).unwrap_or_else(|| name.clone());
    ModelIdentity {
        key: normalize(&name).unwrap_or(key),
        label,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn config() -> VibeConfig {
        VibeConfig::parse(
            r#"
active_model = "Le Chonk"

[[models]]
name = "mistral-large-4"
alias = "Le Chonk"

[[models]]
name = "mistral-large-4"
alias = "Le Chonk - API"

[[models]]
name = "zai-glm-5-3"
alias = "GLM-5.3"

[[models]]
name = "zai-glm-5-3-flash"
alias = "GLM-5.3 Flash"

# Vibe also declares one entry per local provider, aliased to the bare
# canonical name: it must not create a second bucket.
[[models]]
name = "zai-glm-5-3-flash"
alias = "zai-glm-5-3-flash"

[[models]]
name = "deepseek-v4-1-flash-1017"
alias = "DeepSeek v4.1 Flash 1017"
"#,
        )
    }

    #[test]
    fn alias_name_and_versioned_name_share_one_bucket() {
        let cfg = config();
        let alias = identity(Some("Le Chonk"), &cfg);
        assert_eq!(alias.key, "mistral-large-4");
        assert_eq!(alias.label, "Le Chonk");

        // The canonical name groups with the alias, and keeps the alias label.
        assert_eq!(identity(Some("mistral-large-4"), &cfg), alias);
        // Versioned runtime name: same bucket as well.
        assert_eq!(identity(Some("mistral-large-4-0-3"), &cfg), alias);
        // Case variants of the alias too.
        assert_eq!(identity(Some("le-chonk"), &cfg), alias);
    }

    #[test]
    fn provider_variants_share_one_bucket() {
        let cfg = config();
        let plan = identity(Some("Le Chonk"), &cfg);
        // The API provider variant is the same model, only billed differently.
        assert_eq!(identity(Some("Le Chonk - API"), &cfg), plan);
        // The shortest alias names the bucket, not the versioned one.
        assert_eq!(plan.label, "Le Chonk");
    }

    #[test]
    fn undeclared_labels_fall_back_to_their_normalized_form() {
        let cfg = config();
        let glm = identity(Some("GLM-5.3"), &cfg);
        assert_eq!(glm.key, "zai-glm-5-3");
        assert_eq!(glm.label, "GLM-5.3");
        assert_eq!(identity(Some("glm-5-3"), &cfg), glm);
        assert_eq!(identity(Some("zai-glm-5-3"), &cfg), glm);

        // Nothing declared: the raw label is kept for display.
        let custom = identity(Some("Kapitsa 27B"), &cfg);
        assert_eq!(custom.key, "kapitsa-27b");
        assert_eq!(custom.label, "Kapitsa 27B");
        // Spelling variants of an undeclared label still group.
        assert_eq!(identity(Some("kapitsa-27b"), &cfg).key, custom.key);
    }

    #[test]
    fn canonical_name_alias_does_not_split_a_model() {
        let cfg = config();
        // The local provider aliases the flash model to its own name.
        let flash = identity(Some("zai-glm-5-3-flash"), &cfg);
        assert_eq!(flash.key, "zai-glm-5-3-flash");
        assert_eq!(flash.label, "GLM-5.3 Flash");
        assert_eq!(identity(Some("GLM-5.3 Flash"), &cfg), flash);
        // A flash variant never falls back to the base model.
        assert_ne!(flash.key, identity(Some("zai-glm-5-3"), &cfg).key);
    }

    #[test]
    fn missing_or_blank_model_is_unknown() {
        let cfg = config();
        for raw in [None, Some(""), Some("   ")] {
            let id = identity(raw, &cfg);
            assert_eq!(id.key, UNKNOWN_KEY);
            assert!(id.label.is_empty());
        }
    }
}
