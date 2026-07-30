# Generate Trip 后端接口设计

达人包「Generate Trip」功能：用户在表单页选择起点、终点和出发时间，客户端生成一条走真实道路、带真实海拔的模拟行程，保存后跳转详情页。

**设计原则：后端不参与业务计算，只做 Mapbox API 中转站。** 行程创建复用现有 `POST /activity/create`（零改动）；采样点生成、海拔（MapboxMaps SDK 本地取）、时间戳、速度、标题、缩略图全部在客户端完成。后端只需新增 **2 个代理接口**：地点搜索、路线规划。

## 调用时序

```
客户端表单（起点 / 终点 / 出发时间）
  │
  ├─ 0. GET /mapbox/search ────────────→ 后端 ──→ Mapbox Search Box API
  │      ← 地点搜索结果（表单选起点 / 终点时调用）
  │
  ├─ 1. GET /mapbox/directions ────────→ 后端 ──→ Mapbox Directions API
  │      ← 路径 geometry + distance + duration
  │
  ├─ 2. 客户端沿 geometry 重采样出采样点序列，
  │      逐点用 MapboxMaps SDK `mapboxMap.elevation(at:)` 取海拔（无后端参与）
  │
  ├─ 3. 客户端组装 trackDataJSON，离屏地图快照传 S3 得 trackImageURL
  │
  ├─ 4. POST /activity/create（现有接口，原样）
  │      ← activityId
  │
  └─ 5. 跳转详情页（现有路由）
```

## 接口 1：地点搜索中转

```
GET /mapbox/search
```

表单页选择起点 / 终点时的文本搜索。上游用 Mapbox **Search Box API** 的 forward 端点（单次文本检索，无需 session token），相比 Geocoding API 额外覆盖 POI 名称搜索（如 "Starbucks"、"Golden Gate Bridge"）。

### 请求

无 body，query 参数：

| 参数 | 类型 | 必填 | 说明 |
|---|---|---|---|
| `q` | string | 是 | 搜索文本，UTF-8，URL encode |
| `proximity` | string | 否 | 偏好中心 `经度,纬度`（传用户当前位置，结果按距离加权），如 `-122.0839,37.3861` |
| `limit` | int | 否 | 返回条数，默认 10，上限 10（Mapbox 上限） |

### 后端行为

转调 Mapbox Search Box API（参数原样透传，token 用服务端 token）：

```
GET https://api.mapbox.com/search/searchbox/v1/forward
    ?q={q}&limit={limit}&proximity={proximity}
    &access_token={SERVER_TOKEN}
```

取响应 `features[]`，每条映射三个字段透传（`properties.name` / `properties.full_address` / `properties.coordinates`）。

```bash
curl "https://api.mapbox.com/search/searchbox/v1/forward?q=Golden%20Gate%20Bridge&limit=5&access_token=$MAPBOX_TOKEN"
```

### 响应 200

```json
{
  "data": {
    "places": [
      {
        "name": "Golden Gate Bridge",
        "address": "San Francisco, California 94129, United States",
        "coordinate": [-122.4783, 37.8199]
      }
    ]
  }
}
```

| 字段 | 类型 | 说明 |
|---|---|---|
| `places` | array | 搜索结果，按 Mapbox 相关性排序；无结果时为空数组（仍是 200） |
| `name` | string | 地点名（= `properties.name`） |
| `address` | string | 完整地址（= `properties.full_address`，Mapbox 可能缺省，缺省时给 `""`） |
| `coordinate` | [number, number] | `[经度, 纬度]`（= `properties.coordinates` 的 longitude/latitude），直接用于接口 2 的 `origin` / `destination` |

### 错误

| 场景 | HTTP status |
|---|---|
| `q` 缺失或为空 | 400 |
| Mapbox 5xx / 超时 | 502 |

## 接口 2：路线规划中转

```
GET /mapbox/directions
```

### 请求

无 body，query 参数：

| 参数 | 类型 | 必填 | 说明 |
|---|---|---|---|
| `origin` | string | 是 | 起点 `经度,纬度`，如 `-122.0839,37.3861`（Mapbox 坐标顺序 lon,lat） |
| `destination` | string | 是 | 终点 `经度,纬度` |

鉴权与公共 header 同现网（`uid` / `token` / `version` / `platform` / `timeZone`）。

### 后端行为

转调 Mapbox Directions API v5 **driving-traffic** profile（结合实时路况与历史交通；access token 用服务端 secret token，不下发客户端）：

```
GET https://api.mapbox.com/directions/v5/mapbox/driving-traffic/{origin};{destination}
    ?alternatives=false&geometries=geojson&overview=full&steps=true&depart_at=now
    &annotations=distance,duration,speed,congestion
    &access_token={SERVER_TOKEN}
```

从 `routes[0]` 映射以下字段透传（两点路线只有 1 个 leg）。

验证参数用的 curl（token 换成任意有效 token 可直接跑通）：

```bash
curl "https://api.mapbox.com/directions/v5/mapbox/driving-traffic/-122.0839,37.3861;-122.03,37.33?alternatives=false&geometries=geojson&overview=full&steps=true&depart_at=now&annotations=distance,duration,speed,congestion&access_token=$MAPBOX_TOKEN"
```

### 响应 200

```json
{
  "data": {
    "distance": 12345.6,
    "duration": 890.1,
    "durationTypical": 820.3,
    "geometry": {
      "type": "LineString",
      "coordinates": [[-122.0839, 37.3861], [-122.0835, 37.3868]]
    },
    "annotation": {
      "distance": [12.1, 9.8],
      "duration": [1.4, 1.1],
      "speed": [8.6, 8.9],
      "congestion": ["low", "moderate"]
    },
    "trafficSignals": [
      { "location": [-122.056, 37.352], "geometryIndex": 42 }
    ]
  }
}
```

| 字段 | 类型 | 说明 |
|---|---|---|
| `distance` | number | 路径总长度，单位米（= `routes[0].distance`） |
| `duration` | number | 当前路况预计行驶时长，单位秒（= `routes[0].duration`）。**即该 trip 的行驶时长**，不由用户输入 |
| `durationTypical` | number | 典型路况（不考虑实时交通）时长，秒（= `routes[0].duration_typical`） |
| `geometry` | GeoJSON LineString | 完整道路路径，`coordinates` 为 `[lon, lat]` 数组。`overview=full` 未做抽稀 |
| `annotation` | object | = `routes[0].legs[0].annotation` 四个数组**原样透传**，第 i 项对应 `coordinates[i] → coordinates[i+1]` 段：`distance[]`（米）/ `duration[]`（秒）/ `speed[]`（m/s）/ `congestion[]`（low/moderate/heavy/severe/unknown） |
| `trafficSignals` | array | 路线上的交通信号灯：遍历 `legs[].steps[].intersections[]`，取 `traffic_signal == true` 的路口映射为 `{location: [lon, lat], geometryIndex}`（`geometry_index` 对应 `geometry.coordinates` 下标）。仅字段映射，**不透传庞大的 steps 全量** |

### 错误

| 场景 | HTTP status |
|---|---|
| `origin` / `destination` 缺失或格式错 | 400 |
| Mapbox 返回 `code != "Ok"`（`NoRoute` / `NoSegment` 等，两点间无法驾车到达） | 422 |
| Mapbox 5xx / 超时 | 502 |

错误必须用非 2xx status 表达（客户端网络层只认 HTTP status，忽略 body 里的 code/msg）。

## 海拔：客户端本地获取，无后端接口

海拔不走后端。客户端已集成 MapboxMaps SDK（Info.plist 内置 pk token），在离屏 `MapView` 上挂 Terrain-DEM 地形源后，用 `mapboxMap.elevation(at:)` 逐采样点取真实地形高程：

```swift
// style 加载完成后挂载地形源
var demSource = RasterDemSource(id: "mapbox-dem")
demSource.url = "mapbox://mapbox.mapbox-terrain-dem-v1"
demSource.tileSize = 514
demSource.maxzoom = 14
try mapboxMap.addSource(demSource)
try mapboxMap.setTerrain(Terrain(sourceId: demSource.id))

// 高程瓦片加载完成后逐点查询
if let elevation = mapboxMap.elevation(at: coordinate) {
    // 地面海拔（米）
}
```

注意（客户端实现细节，后端无需关心）：`elevation(at:)` 返回 `nil` 表示该位置的高程瓦片尚未加载或不在当前相机可视范围内——需要先把相机 fit 到整条路径、等待瓦片加载完成再批量取值；长路线可分段移动相机取值，取不到的点海拔填 0 兜底。

## 客户端生成口径（后端无需实现，供联调对齐）

- **纵向动力学模拟（非匀速、非阶梯）**：以 `annotation.speed[i]` 为各段目标巡航速度（已含实时路况快慢），车辆按舒适加减速度（加速 1.0~1.6 / 制动 1.4~2.2 m/s²，每次生成随机取值）在目标间渐变；起步从 0 加速、信号灯与终点按刹车包络 `v ≤ √(2·a·d)` 平滑刹停；巡航期速度带 ±12% 的平滑随机涨落。内部 0.25s 步长积分、1s 网格出样；加减速段样本作为关键帧强制入轨（不受 10m 距离过滤），起步/刹车的渐变序列在图表上完整可见。`annotation` 缺失时退化为全程基准速度（`distance ÷ duration`）并叠加 ±40% 的均值回归慢漂移合成 stop-and-go 车流（单程 ETA 允许 ±20% 统计偏差），后端契约升级后自动切换为真实分段速度。
- **信号灯模拟停车**：从 `trafficSignals` 随机取约 40%（相邻停车点间距 ≥ 50m，距起终点 30m 内豁免），各停 10~40s。刹停低速点必上轨迹（到站关键帧），停留期表现为时间空洞（不产生新点、时间戳跳过）——与真实录制静止时因距离过滤无新点的形态一致。**总时长 = 巡航时间 + 加减速损耗 + Σ停留**，较 `duration` 略长（停留时长是模拟值，Mapbox 不提供单灯实时相位）。
- **采样密度**：与真实驾驶记录一致——1Hz 采样网格 + 与上一保留点距离 ≥ 10m 才入轨（driving 距离过滤，低速/停车段自然稀疏），首末点与到站点必发。
- **轨迹点结构**：与真实行程完全一致的 `[[TrackPoint]]` JSON 字符串（`trackDataJSON`），单段（无暂停分段）：

  ```json
  [[{"latitude": 37.3861, "longitude": -122.0839, "timestamp": 1753660800,
     "speed": 13.9, "altitude": 30.5, "horizontalAccuracy": 5, "verticalAccuracy": 5}]]
  ```

  `altitude` 由客户端 MapboxMaps SDK `elevation(at:)` 本地取值（见上节）；`timestamp` 为 unix 秒、严格递增（停车处跳变）。
- **出发时间**：Now = 行程视为「刚结束」，`startTime = 提交时刻 − 总时长`；Custom = 用户所选，若 `所选 + 总时长 > 当前` 则整体回退为「刚结束」——两种情况下结束时间都不晚于当前，**现有 `/activity/create` 的时间校验无需任何放宽**。
- **标题**：复用现有「按时段自动生成标题」逻辑（Early morning / Morning / Midday / Afternoon / Evening / Night / Late night / Midnight drive），以 startTime 在用户时区的小时为准。
- **缩略图**：客户端离屏地图快照 → S3 直传 → `trackImageURL`，与真实记录一致。

## 后端改动清单

1. 新增 `GET /mapbox/search`（Search Box API 中转）。
2. 新增 `GET /mapbox/directions`（Directions API 中转）。
3. 配置服务端 Mapbox access token（服务端持有，不下发；现有客户端 pk token 不动）。
4. `POST /activity/create` 及其余现有接口**零改动**。
5. 限流建议：达人包与商店包同 bundle id，服务端无法区分，两个代理接口按 `uid` 限流（搜索接口用户逐字输入时调用较频繁，可放宽到如 600 次/小时，directions 60 次/小时）防滥用。

## 备注

- 生成的行程走现有 create 落库后，列表 / 详情 / 回放 / 热力图 / Trends 全链路无需感知「模拟」属性，自然可用。
