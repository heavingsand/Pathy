# Generate Trip 后端接口设计

达人包「Generate Trip」功能：用户在表单页选择起点、终点和出发时间，客户端生成一条走真实道路、带真实海拔的模拟行程，保存后跳转详情页。

**设计原则：后端不参与业务计算，只做 Mapbox API 中转站。** 行程创建复用现有 `POST /activity/create`（零改动）；采样点生成、时间戳、速度、标题、缩略图全部在客户端完成。后端只需新增 **2 个代理接口**。

## 调用时序

```
客户端表单（起点 / 终点 / 出发时间）
  │
  ├─ 1. GET /mapbox/directions ────────→ 后端 ──→ Mapbox Directions API
  │      ← 路径 geometry + distance + duration
  │
  ├─ 2. 客户端沿 geometry 重采样出采样点序列
  │
  ├─ 3. GET /mapbox/terrain-tile/{z}/{x}/{y}（若干张）──→ 后端 ──→ Mapbox Terrain-DEM
  │      ← 高程瓦片 PNG，客户端本地解码出各采样点海拔
  │
  ├─ 4. 客户端组装 trackDataJSON，离屏地图快照传 S3 得 trackImageURL
  │
  ├─ 5. POST /activity/create（现有接口，原样）
  │      ← activityId
  │
  └─ 6. 跳转详情页（现有路由）
```

## 接口 1：路线规划中转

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

转调 Mapbox Directions API v5（access token 用服务端 secret token，不下发客户端）：

```
GET https://api.mapbox.com/directions/v5/mapbox/driving/{origin};{destination}
    ?alternatives=false&geometries=geojson&overview=full&steps=false
    &access_token={SERVER_TOKEN}
```

取响应中 `routes[0]` 的 `distance` / `duration` / `geometry` 三个字段透传。

验证参数用的 curl（token 换成任意有效 token 可直接跑通）：

```bash
curl "https://api.mapbox.com/directions/v5/mapbox/driving/-122.0839,37.3861;-122.03,37.33?alternatives=false&geometries=geojson&overview=full&steps=false&access_token=$MAPBOX_TOKEN"
```

### 响应 200

```json
{
  "data": {
    "distance": 12345.6,
    "duration": 890.1,
    "geometry": {
      "type": "LineString",
      "coordinates": [[-122.0839, 37.3861], [-122.0835, 37.3868]]
    }
  }
}
```

| 字段 | 类型 | 说明 |
|---|---|---|
| `distance` | number | 路径总长度，单位米（= Mapbox `routes[0].distance`） |
| `duration` | number | 预计行驶时长，单位秒（= Mapbox `routes[0].duration`）。**即该 trip 的总时长**，不由用户输入 |
| `geometry` | GeoJSON LineString | 完整道路路径，`coordinates` 为 `[lon, lat]` 数组。`overview=full` 未做抽稀，客户端可直接重采样 |

### 错误

| 场景 | HTTP status |
|---|---|
| `origin` / `destination` 缺失或格式错 | 400 |
| Mapbox 返回 `code != "Ok"`（`NoRoute` / `NoSegment` 等，两点间无法驾车到达） | 422 |
| Mapbox 5xx / 超时 | 502 |

错误必须用非 2xx status 表达（客户端网络层只认 HTTP status，忽略 body 里的 code/msg）。

## 接口 2：高程瓦片透传

```
GET /mapbox/terrain-tile/{z}/{x}/{y}
```

后端**零计算**，原样透传瓦片字节；海拔解码在客户端完成，因此没有点数上限，任意长度的行程都能取全海拔。

### 请求

无 body，路径参数：

| 参数 | 类型 | 说明 |
|---|---|---|
| `z` | int | 瓦片缩放级别，客户端固定传 14（Terrain-DEM 最高精度层级） |
| `x` / `y` | int | Slippy Map 瓦片坐标，客户端由经纬度算出 |

客户端瓦片坐标换算（后端无需关心，仅备查）：

```
x = floor((lon + 180) / 360 × 2^z)
y = floor((1 − ln(tan(latRad) + sec(latRad)) / π) / 2 × 2^z)
```

### 后端行为

```
GET https://api.mapbox.com/v4/mapbox.mapbox-terrain-dem-v1/{z}/{x}/{y}.pngraw
    ?access_token={SERVER_TOKEN}
```

响应字节原样返回。**强烈建议按 `z/x/y` 做服务端缓存**（地形数据几乎不变，可长期缓存；同一条路线的采样点会大量命中相同瓦片）。

```bash
curl -o tile.png "https://api.mapbox.com/v4/mapbox.mapbox-terrain-dem-v1/14/2621/6333.pngraw?access_token=$MAPBOX_TOKEN"
```

### 响应 200

**二进制 PNG**（512×512 Terrain-DEM 瓦片），`Content-Type: image/png`，建议带 `Cache-Control: max-age=86400`。

> 注意：这是唯一**不走** `{"data": ...}` JSON 包装的接口，返回原始二进制。

客户端解码方式（备查）：读像素 RGB，`height = -10000 + (R × 256² + G × 256 + B) × 0.1`，单位米。

### 错误

| 场景 | HTTP status |
|---|---|
| Mapbox 404（海洋等无数据区域） | 透传 404，客户端该区域海拔按 0 处理 |
| Mapbox 5xx / 超时 | 502 |

## 客户端生成口径（后端无需实现，供联调对齐）

- **基准速度**：`v = distance ÷ duration`（接口 1 返回值），仅内部计算用，用户不输入速度。
- **采样密度**：与真实驾驶记录一致（真实录制 = driving 10m 距离过滤 + GPS 1Hz 封顶）。采样间距 = `max(10m, v × 1s)`，沿 geometry 按弧长等距插值。
- **轨迹点结构**：与真实行程完全一致的 `[[TrackPoint]]` JSON 字符串（`trackDataJSON`），单段（无暂停）：

  ```json
  [[{"latitude": 37.3861, "longitude": -122.0839, "timestamp": 1753660800,
     "speed": 13.9, "altitude": 30.5, "horizontalAccuracy": 5, "verticalAccuracy": 5}]]
  ```

  每点 `speed = v`（恒为有限正数）；`altitude` 由接口 2 瓦片解码；`timestamp` 为 unix 秒，首点 = startTime、末点 = startTime + duration、按序均匀分布（严格递增）。
- **出发时间**：Custom = 用户所选（表单校验 `所选时间 + duration ≤ 当前`）；Now = 行程视为「刚结束」，`startTime = 提交时刻 − duration`——两种情况下结束时间都不晚于当前，**现有 `/activity/create` 的时间校验无需任何放宽**。
- **标题**：复用现有「按时段自动生成标题」逻辑（Early morning / Morning / Midday / Afternoon / Evening / Night / Late night / Midnight drive），以 startTime 在用户时区的小时为准。
- **缩略图**：客户端离屏地图快照 → S3 直传 → `trackImageURL`，与真实记录一致。

## 后端改动清单

1. 新增 `GET /mapbox/directions`（Directions API 中转）。
2. 新增 `GET /mapbox/terrain-tile/{z}/{x}/{y}`（Terrain-DEM 瓦片透传 + 缓存）。
3. 配置服务端 Mapbox access token（服务端持有，不下发；现有客户端 pk token 不动）。
4. `POST /activity/create` 及其余现有接口**零改动**。
5. 限流建议：达人包与商店包同 bundle id，服务端无法区分，两个代理接口按 `uid` 限流（如 60 次/小时）防滥用。

## 备注

- `/mapbox/` 命名空间预留给后续表单页的地点搜索（Mapbox Geocoding / Search Box API 中转）。
- 生成的行程走现有 create 落库后，列表 / 详情 / 回放 / 热力图 / Trends 全链路无需感知「模拟」属性，自然可用。
