# KamiCup - 運転うまさ測定アプリ 仕様書

## コンセプト

Initial D（アニメ）の「水コップ走行」を再現。
紙コップに水を入れて運転し、水を回すように荷重移動を行うことで乗り心地よく・うまい運転を実現するシーンを、iPhoneのGセンサーでデジタル体験する。

**「水を溢れさせず、かつ水を回せたら上級ドライバー」**

---

## プラットフォーム・技術スタック

| 要素 | 技術 |
|---|---|
| OS | iOS |
| 言語 | Swift |
| UI | SwiftUI |
| 3Dグラフィクス | SceneKit |
| センサー | CoreMotion（100Hz） |
| データ保存 | SwiftData（ローカルのみ） |
| グラフ | Swift Charts |

---

## 画面構成

```
タブ1: 走行画面（リアルタイム）
タブ2: 結果画面（走行終了後）
タブ3: 履歴画面（過去の走行一覧）
```

---

## 走行画面

### レイアウト
- 中央: SceneKit製 3Dコップ（ガラス素材）
- 上部: スムーズネススコア（0〜1000点）
- 下部: 溢れペナルティ / スピンボーナスのリアルタイム表示
- 右下: 開始 / 停止ボタン

### 走行開始・終了
- **開始**: 手動ボタン（タップで計測スタート）
- **終了**: 手動ボタン（タップで計測停止、結果画面へ遷移）
- 自動停止なし

### 3Dコップの挙動

| 状態 | 見た目 |
|---|---|
| 平常（G小） | 静かな水面 |
| G閾値超え → 溢れ | 水が飛び出すアニメーション + 水量が減る |
| スピン検出中 | 水面に渦巻きエフェクト（パーティクル）+ 発光演出 |
| 長時間スピン | コップ全体が輝く特殊エフェクト |

---

## センサー・測定仕様

### 測定軸

| 軸 | 意味 | 溢れ閾値 |
|---|---|---|
| 横G（Gx） | コーナリング | 0.4G |
| 縦G（Gy） | 加減速（加速・制動） | 0.3G |
| 合成G（√Gx²+Gy²） | 複合荷重 | 0.5G |
| 上下G（Gz） | 路面の凹凸（参考値） | — |

### サンプリング
- `CMMotionManager` を 100Hz で駆動
- ローパスフィルタ（ノイズ除去）を適用後にスコア計算へ送る

### キャリブレーション
- 走行開始前にスマホを車載マウントへ固定
- 「キャリブレーション」ボタンを押すと重力ベクトルから水平基準を自動算出

---

## スコアリング仕様

### 構造

```
総合スコア = 1000 − 溢れペナルティ + スピンボーナス
```

### 軸1: 溢れペナルティ（減点）

- 各軸の閾値を超えた場合、**超過量の積分**で連続減点
- 瞬間超過ではなく超過量×時間の積分 → 少しの超過は小ペナルティ

```
spillPenalty += (G - threshold) × Δt × penaltyCoefficient
```

### 軸2: スピンボーナス（加点）

**「水が回っている」の定義:**
合成Gベクトル (Gx, Gy) が G-サークル上を一定速度・一定半径で回転している状態。

```
θ(t) = atan2(Gx, Gy)   // Gベクトルの角度
ω(t) = dθ/dt            // 角速度
```

**スピン検出条件（3条件すべて満たす時）:**

| 条件 | 内容 |
|---|---|
| ω の分散が小さい | 角速度が一定 = 滑らかに向きが変わっている |
| Gの大きさ: 0.15G〜0.35G | 荷重はかかっているが溢れていない |
| 継続時間 > 1.5秒 | 瞬間ではなく持続したスムーズさ |

→ 3条件が揃った継続時間に比例してボーナス加点

**実走行での対応シーン:**
- コーナー進入で制動→旋回へ滑らかに移行する時
- ヘアピンでの荷重の「旋回」
- 複合コーナーでの連続荷重移動

---

## データモデル

```swift
struct DrivingSession {
    let id: UUID
    let startTime: Date
    let duration: TimeInterval
    var samples: [GSample]         // 100Hz 記録
    var spillEvents: [SpillEvent]  // 溢れイベントログ
    var spinEvents: [SpinEvent]    // スピン検出ログ
    var finalScore: Score
}

struct GSample {
    let timestamp: TimeInterval
    let gx: Double   // 横G
    let gy: Double   // 縦G
    let gz: Double   // 上下G
}

struct SpillEvent {
    let timestamp: TimeInterval
    let axis: Axis           // x / y / combined
    let excessG: Double      // 超過量
    let penalty: Double      // 減点量
}

struct SpinEvent {
    let startTime: TimeInterval
    let duration: TimeInterval
    let avgAngularVelocity: Double
    let bonus: Double        // 加点量
}

struct Score {
    let basePoints: Double        // 1000点
    let spillPenalty: Double      // 溢れ積分合計
    let spinBonus: Double         // スピン継続時間×係数
    var total: Double { basePoints - spillPenalty + spinBonus }
}
```

---

## 結果画面

走行終了後に表示。

- 総合スコア（大きく表示）
- 溢れペナルティ / スピンボーナスの内訳
- **Gサークル（散布図）**: 横軸=横G、縦軸=縦G。全サンプルをプロット、溢れ/スピン区間を色分け
- **タイムライン**: 走行中のG変化グラフ、溢れ・スピンイベントをマーカー表示

---

## 履歴画面

- 過去の走行セッション一覧（日時・スコア）
- スコア推移グラフ（Swift Charts）
- セッションをタップ → 結果画面へ遷移

---

## 実装順序（計画）

1. **CoreMotion層** — G取得・フィルタリング・Jerk/スピン検出ロジック
2. **スコアリング層** — 溢れ積分・スピンボーナス計算
3. **SceneKit水コップ** — 3Dモデル・水面シェーダ・エフェクト
4. **走行画面UI** — SwiftUI + リアルタイム更新
5. **結果画面** — Gサークル・タイムライン（Swift Charts）
6. **履歴画面** — SwiftData 永続化 + 一覧表示

---

## 未対応事項（スコープ外）

- GPS連携・地図表示
- 複数ユーザーのスコア共有
- Android対応
