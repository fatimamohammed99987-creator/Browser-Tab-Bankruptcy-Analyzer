## Overview

This PR introduces two smart contracts that form the Browser Tab Bankruptcy Analyzer system - a blockchain-based solution for tracking and analyzing browser tab hoarding behavior.

## Motivation

Modern web browsing creates unique challenges around tab accumulation. Users open tabs with good intentions but accumulate hundreds spanning months or years. This system provides on-chain tracking and analysis of this behavior, offering insights into digital hoarding patterns.

## Changes

### New Smart Contracts

#### 1. `stackoverflow-solution-archaeology.clar` (330 lines)

Tracks StackOverflow solution tabs that users keep open for extended periods.

**Key Features:**
- Tab registration with URL, problem context, and tags
- Timestamp tracking using blockchain height
- Tab closure management (resolved vs. forgotten)
- Decay metrics calculation based on age
- Per-user statistics and global analytics
- Five decay levels: fresh → aging → stale → decayed → archaeological

**Core Functions:**
- `register-stackoverflow-tab` - Register new tab with context
- `close-tab-resolved` - Mark tab as successfully resolved
- `close-tab-forgotten` - Mark tab as abandoned
- `calculate-decay-metrics` - Compute tab decay level
- `get-tab-info` - Retrieve tab details
- `get-user-stats` - Get user's tab statistics
- `get-global-stats` - View global metrics

#### 2. `article-hoarding-guilt-metrics.clar` (469 lines)

Calculates emotional and practical weight of accumulated "Read Later" articles.

**Key Features:**
- Article inventory management
- Guilt score calculation based on age
- Category-based organization and statistics
- Priority tagging system
- Reading time tracking
- Procrastination level assessment

**Core Functions:**
- `add-article` - Add new article to Read Later list
- `mark-article-read` - Record article completion
- `abandon-article` - Remove without reading
- `calculate-article-guilt` - Compute guilt metrics
- `calculate-user-guilt` - Aggregate user guilt score
- `get-procrastination-level` - Assess procrastination severity

### Data Structures

**StackOverflow Contract:**
- Main tab tracking with ownership and timestamps
- User statistics (total, resolved, forgotten tabs)
- Decay metrics per tab
- Per-user counters

**Article Hoarding Contract:**
- Article tracking with title, URL, category
- User guilt profiles with scores and reading time
- Category statistics
- Article guilt metrics with psychological weight

### Technical Details

- **Language:** Clarity smart contracts
- **Block-based timing:** Uses `stacks-block-height` for temporal measurements
- **User isolation:** All data partitioned by principal
- **Privacy-focused:** User-controlled data management
- **No cross-contract dependencies:** Fully independent contracts

### Threshold Constants

**Decay Thresholds (StackOverflow):**
- Low: 144 blocks (~1 day)
- Medium: 1,008 blocks (~1 week)
- High: 4,320 blocks (~1 month)
- Critical: 34,560 blocks (~8 months)

**Guilt Thresholds (Article Hoarding):**
- Fresh: 1,008 blocks (~1 week)
- Old: 4,320 blocks (~1 month)
- Ancient: 17,280 blocks (~4 months)

## Testing

All contracts pass `clarinet check` validation with only standard unchecked data warnings (expected for user input parameters).

Run checks:
```bash
clarinet check
```

## Contract Statistics

- **Total Lines:** 799 lines of Clarity code
- **stackoverflow-solution-archaeology:** 330 lines
- **article-hoarding-guilt-metrics:** 469 lines
- **Public Functions:** 13 across both contracts
- **Read-Only Functions:** 15 across both contracts
- **Private Functions:** 11 across both contracts

## Future Enhancements

- Browser extension integration for real-time tracking
- Web dashboard for visualization
- Cross-contract analytics
- Machine learning-based recommendations
- Gamification elements
- Social comparison features (anonymous)

## Security Considerations

- All mutable operations verify `tx-sender` ownership
- No admin privileges or ownership transfers
- Immutable historical records
- User data isolation
- No token or financial operations

## Breaking Changes

None - this is initial implementation.

## Documentation

Comprehensive README.md includes:
- System overview and problem statement
- Feature descriptions
- Technical architecture
- Installation instructions
- Usage examples
- Development roadmap

---

**Contract Files:**
- `contracts/stackoverflow-solution-archaeology.clar`
- `contracts/article-hoarding-guilt-metrics.clar`
- `tests/stackoverflow-solution-archaeology.test.ts`
- `tests/article-hoarding-guilt-metrics.test.ts`
