// Bounded model of `RequestPacer` (packages/core/src/request-pacer.ts): foreground and background
// lanes for AI requests. Tests: packages/core/src/request-shaping.test.ts ("pacer holds background
// work while a foreground request runs", "pacer runs background work one at a time by default, in
// order", "pacer lets wider work run several at once").
//
// State and action mapping to the production code:
//   foreground    `this.foreground`, requests in flight in the foreground lane.
//   background    `this.background`, requests in flight in the background lane.
//   waiters       `this.waiters`, the queue of background requests waiting in `start`, each with its
//                 width `w = Math.max(1, Math.floor(width))` (widths 1 and 2 here).
//   reqs          one entry per request: not yet started, waiting, running or finished.
//   arrive(r)     `start(lane, width)`. Foreground: `foreground += 1`, no waiting. Background:
//                 starts at once when `!waiters.length && foreground === 0 && background < w`, else
//                 joins the queue.
//   finish(r)     `finish(lane)`: decrement that lane, then `resumeWaiting()`, which starts queued
//                 requests from the head while `foreground === 0` and `background < head.width`.
//                 A started waiter takes its slot synchronously (`background += 1` before `resolve()`),
//                 so the slot is what "starts" means here; `run` is `start` + `finish`.
//   Ghosts: `bgArrivals`/`bgStarts` record the order background requests called `start` and got a
//   slot; `lastBgWidth` is the width of the background request that most recently got a slot;
//   `fgAtLastBgStart` is the foreground count at that moment.
//
// Modules: `RequestPacer` mirrors production. `Before` is the plausible buggy design that admits
// background work by width alone, without checking for foreground requests in flight. The mutations
// `NoWidthGate` (resume ignores the head's width), `LifoQueue` (newest waiter first) and
// `NoResumeOnForegroundFinish` (only a finishing background request resumes waiters) each drop one
// other guard, so every property has a design that breaks it.

// Production pacer.
module RequestPacer {
  pure val GATE_FOREGROUND = true
  pure val GATE_WIDTH = true
  pure val FIFO = true
  pure val RESUME_ON_FOREGROUND_FINISH = true

  pure val REQUESTS = 1.to(4)
  pure val WIDTHS = Set(1, 2)
  pure val LANES = Set("foreground", "background")

  type Waiter = { id: int, width: int }
  type Req = { status: str, lane: str, width: int }

  var foreground: int
  var background: int
  var waiters: List[Waiter]
  var reqs: int -> Req
  var bgArrivals: List[int]
  var bgStarts: List[int]
  var lastBgWidth: int
  var fgAtLastBgStart: int

  action init = all {
    foreground' = 0,
    background' = 0,
    waiters' = List(),
    reqs' = REQUESTS.mapBy(r => { status: "new", lane: "background", width: 1 }),
    bgArrivals' = List(),
    bgStarts' = List(),
    lastBgWidth' = 0,
    fgAtLastBgStart' = 0,
  }

  pure def headOf(ws: List[Waiter]): Waiter = if (FIFO) ws[0] else ws[ws.length() - 1]
  pure def restOf(ws: List[Waiter]): List[Waiter] =
    if (FIFO) ws.slice(1, ws.length()) else ws.slice(0, ws.length() - 1)

  type Resume = { bg: int, ws: List[Waiter], starts: List[int], lastWidth: int, reqs: int -> Req }

  // `resumeWaiting()`: the loop runs at most once per waiter.
  pure def resume(fg: int, s0: Resume): Resume =
    REQUESTS.fold(s0, (s, _) =>
      if ((not(GATE_FOREGROUND) or fg == 0) and s.ws.length() > 0
          and (not(GATE_WIDTH) or s.bg < headOf(s.ws).width)) {
        val first = headOf(s.ws)
        {
          bg: s.bg + 1,
          ws: restOf(s.ws),
          starts: s.starts.append(first.id),
          lastWidth: first.width,
          reqs: s.reqs.set(first.id, { ...s.reqs.get(first.id), status: "running" }),
        }
      } else s)

  action arrive(r: int, lane: str, w: int): bool = all {
    reqs.get(r).status == "new",
    if (lane == "foreground") all {
      foreground' = foreground + 1,
      reqs' = reqs.set(r, { status: "running", lane: lane, width: 1 }),
      background' = background, waiters' = waiters, bgArrivals' = bgArrivals, bgStarts' = bgStarts,
      lastBgWidth' = lastBgWidth, fgAtLastBgStart' = fgAtLastBgStart,
    } else if (waiters.length() == 0 and (not(GATE_FOREGROUND) or foreground == 0)
               and (not(GATE_WIDTH) or background < w)) all {
      background' = background + 1,
      reqs' = reqs.set(r, { status: "running", lane: lane, width: w }),
      bgArrivals' = bgArrivals.append(r),
      bgStarts' = bgStarts.append(r),
      lastBgWidth' = w,
      fgAtLastBgStart' = foreground,
      foreground' = foreground, waiters' = waiters,
    } else all {
      waiters' = waiters.append({ id: r, width: w }),
      reqs' = reqs.set(r, { status: "waiting", lane: lane, width: w }),
      bgArrivals' = bgArrivals.append(r),
      foreground' = foreground, background' = background, bgStarts' = bgStarts,
      lastBgWidth' = lastBgWidth, fgAtLastBgStart' = fgAtLastBgStart,
    },
  }

  action finish(r: int): bool = {
    val req = reqs.get(r)
    val fg = if (req.lane == "foreground") max0(foreground - 1) else foreground
    val bg = if (req.lane == "background") max0(background - 1) else background
    val done = reqs.set(r, { ...req, status: "done" })
    val resumes = req.lane == "background" or RESUME_ON_FOREGROUND_FINISH
    val unchanged = { bg: bg, ws: waiters, starts: bgStarts, lastWidth: lastBgWidth, reqs: done }
    val s = if (resumes) resume(fg, unchanged) else unchanged
    val startedAny = s.starts.length() > bgStarts.length()
    all {
      req.status == "running",
      foreground' = fg,
      background' = s.bg,
      waiters' = s.ws,
      reqs' = s.reqs,
      bgArrivals' = bgArrivals,
      bgStarts' = s.starts,
      lastBgWidth' = s.lastWidth,
      fgAtLastBgStart' = if (startedAny) fg else fgAtLastBgStart,
    }
  }

  pure def max0(n: int): int = if (n < 0) 0 else n

  action stutter: bool = all {
    foreground' = foreground, background' = background, waiters' = waiters, reqs' = reqs,
    bgArrivals' = bgArrivals, bgStarts' = bgStarts, lastBgWidth' = lastBgWidth,
    fgAtLastBgStart' = fgAtLastBgStart,
  }

  action step = any {
    nondet r = REQUESTS.oneOf()
    nondet lane = LANES.oneOf()
    nondet w = WIDTHS.oneOf()
    any { arrive(r, lane, w), finish(r) },
    stutter,
  }

  // A background request never gets a slot while a foreground request is in flight.
  val noBackgroundStartDuringForeground = fgAtLastBgStart == 0

  // A width-w background request starts only while fewer than w background requests are in flight,
  // so the background count never exceeds the width of the background request that started last
  // (with width 1 everywhere: at most one background request at a time).
  val backgroundWithinWidth = background <= lastBgWidth

  // Background requests get slots in the order they called `start`.
  val fifoBackground =
    bgStarts.length() <= bgArrivals.length()
    and bgStarts.indices().forall(i => bgStarts[i] == bgArrivals[i])

  // Default-width work runs one request at a time: a width-1 request starts only while no background
  // request is in flight, so at most one width-1 background request is ever in flight.
  val oneNarrowAtATime =
    REQUESTS.filter(r => reqs.get(r).status == "running" and reqs.get(r).lane == "background"
      and reqs.get(r).width == 1).size() <= 1

  // No waiter is stranded: while no foreground request runs, the head of the queue waits only because
  // its width is taken by background requests that will finish and release it.
  val noStrandedWaiter =
    not(foreground == 0 and waiters.length() > 0) or background >= waiters[0].width

  // NOT guaranteed (documents a limitation; fails on every module): a width-1 request can be in
  // flight next to others, because a later wider request is admitted while it runs (width-1 request
  // running, width-2 request arrives: 1 < 2, so it starts).
  val backgroundWithinEveryWidth =
    REQUESTS.forall(r => not(reqs.get(r).status == "running" and reqs.get(r).lane == "background")
      or background <= reqs.get(r).width)
}

// Plausible buggy design: background starts by width alone, even while a foreground request runs.
module Before {
  pure val GATE_FOREGROUND = false
  pure val GATE_WIDTH = true
  pure val FIFO = true
  pure val RESUME_ON_FOREGROUND_FINISH = true

  pure val REQUESTS = 1.to(4)
  pure val WIDTHS = Set(1, 2)
  pure val LANES = Set("foreground", "background")

  type Waiter = { id: int, width: int }
  type Req = { status: str, lane: str, width: int }

  var foreground: int
  var background: int
  var waiters: List[Waiter]
  var reqs: int -> Req
  var bgArrivals: List[int]
  var bgStarts: List[int]
  var lastBgWidth: int
  var fgAtLastBgStart: int

  action init = all {
    foreground' = 0,
    background' = 0,
    waiters' = List(),
    reqs' = REQUESTS.mapBy(r => { status: "new", lane: "background", width: 1 }),
    bgArrivals' = List(),
    bgStarts' = List(),
    lastBgWidth' = 0,
    fgAtLastBgStart' = 0,
  }

  pure def headOf(ws: List[Waiter]): Waiter = if (FIFO) ws[0] else ws[ws.length() - 1]
  pure def restOf(ws: List[Waiter]): List[Waiter] =
    if (FIFO) ws.slice(1, ws.length()) else ws.slice(0, ws.length() - 1)

  type Resume = { bg: int, ws: List[Waiter], starts: List[int], lastWidth: int, reqs: int -> Req }

  // `resumeWaiting()`: the loop runs at most once per waiter.
  pure def resume(fg: int, s0: Resume): Resume =
    REQUESTS.fold(s0, (s, _) =>
      if ((not(GATE_FOREGROUND) or fg == 0) and s.ws.length() > 0
          and (not(GATE_WIDTH) or s.bg < headOf(s.ws).width)) {
        val first = headOf(s.ws)
        {
          bg: s.bg + 1,
          ws: restOf(s.ws),
          starts: s.starts.append(first.id),
          lastWidth: first.width,
          reqs: s.reqs.set(first.id, { ...s.reqs.get(first.id), status: "running" }),
        }
      } else s)

  action arrive(r: int, lane: str, w: int): bool = all {
    reqs.get(r).status == "new",
    if (lane == "foreground") all {
      foreground' = foreground + 1,
      reqs' = reqs.set(r, { status: "running", lane: lane, width: 1 }),
      background' = background, waiters' = waiters, bgArrivals' = bgArrivals, bgStarts' = bgStarts,
      lastBgWidth' = lastBgWidth, fgAtLastBgStart' = fgAtLastBgStart,
    } else if (waiters.length() == 0 and (not(GATE_FOREGROUND) or foreground == 0)
               and (not(GATE_WIDTH) or background < w)) all {
      background' = background + 1,
      reqs' = reqs.set(r, { status: "running", lane: lane, width: w }),
      bgArrivals' = bgArrivals.append(r),
      bgStarts' = bgStarts.append(r),
      lastBgWidth' = w,
      fgAtLastBgStart' = foreground,
      foreground' = foreground, waiters' = waiters,
    } else all {
      waiters' = waiters.append({ id: r, width: w }),
      reqs' = reqs.set(r, { status: "waiting", lane: lane, width: w }),
      bgArrivals' = bgArrivals.append(r),
      foreground' = foreground, background' = background, bgStarts' = bgStarts,
      lastBgWidth' = lastBgWidth, fgAtLastBgStart' = fgAtLastBgStart,
    },
  }

  action finish(r: int): bool = {
    val req = reqs.get(r)
    val fg = if (req.lane == "foreground") max0(foreground - 1) else foreground
    val bg = if (req.lane == "background") max0(background - 1) else background
    val done = reqs.set(r, { ...req, status: "done" })
    val resumes = req.lane == "background" or RESUME_ON_FOREGROUND_FINISH
    val unchanged = { bg: bg, ws: waiters, starts: bgStarts, lastWidth: lastBgWidth, reqs: done }
    val s = if (resumes) resume(fg, unchanged) else unchanged
    val startedAny = s.starts.length() > bgStarts.length()
    all {
      req.status == "running",
      foreground' = fg,
      background' = s.bg,
      waiters' = s.ws,
      reqs' = s.reqs,
      bgArrivals' = bgArrivals,
      bgStarts' = s.starts,
      lastBgWidth' = s.lastWidth,
      fgAtLastBgStart' = if (startedAny) fg else fgAtLastBgStart,
    }
  }

  pure def max0(n: int): int = if (n < 0) 0 else n

  action stutter: bool = all {
    foreground' = foreground, background' = background, waiters' = waiters, reqs' = reqs,
    bgArrivals' = bgArrivals, bgStarts' = bgStarts, lastBgWidth' = lastBgWidth,
    fgAtLastBgStart' = fgAtLastBgStart,
  }

  action step = any {
    nondet r = REQUESTS.oneOf()
    nondet lane = LANES.oneOf()
    nondet w = WIDTHS.oneOf()
    any { arrive(r, lane, w), finish(r) },
    stutter,
  }

  // A background request never gets a slot while a foreground request is in flight.
  val noBackgroundStartDuringForeground = fgAtLastBgStart == 0

  // A width-w background request starts only while fewer than w background requests are in flight,
  // so the background count never exceeds the width of the background request that started last
  // (with width 1 everywhere: at most one background request at a time).
  val backgroundWithinWidth = background <= lastBgWidth

  // Background requests get slots in the order they called `start`.
  val fifoBackground =
    bgStarts.length() <= bgArrivals.length()
    and bgStarts.indices().forall(i => bgStarts[i] == bgArrivals[i])

  // Default-width work runs one request at a time: a width-1 request starts only while no background
  // request is in flight, so at most one width-1 background request is ever in flight.
  val oneNarrowAtATime =
    REQUESTS.filter(r => reqs.get(r).status == "running" and reqs.get(r).lane == "background"
      and reqs.get(r).width == 1).size() <= 1

  // No waiter is stranded: while no foreground request runs, the head of the queue waits only because
  // its width is taken by background requests that will finish and release it.
  val noStrandedWaiter =
    not(foreground == 0 and waiters.length() > 0) or background >= waiters[0].width

  // NOT guaranteed (documents a limitation; fails on every module): a width-1 request can be in
  // flight next to others, because a later wider request is admitted while it runs (width-1 request
  // running, width-2 request arrives: 1 < 2, so it starts).
  val backgroundWithinEveryWidth =
    REQUESTS.forall(r => not(reqs.get(r).status == "running" and reqs.get(r).lane == "background")
      or background <= reqs.get(r).width)
}

// Mutation: background ignores width; every waiter starts as soon as the foreground lane is idle.
module NoWidthGate {
  pure val GATE_FOREGROUND = true
  pure val GATE_WIDTH = false
  pure val FIFO = true
  pure val RESUME_ON_FOREGROUND_FINISH = true

  pure val REQUESTS = 1.to(4)
  pure val WIDTHS = Set(1, 2)
  pure val LANES = Set("foreground", "background")

  type Waiter = { id: int, width: int }
  type Req = { status: str, lane: str, width: int }

  var foreground: int
  var background: int
  var waiters: List[Waiter]
  var reqs: int -> Req
  var bgArrivals: List[int]
  var bgStarts: List[int]
  var lastBgWidth: int
  var fgAtLastBgStart: int

  action init = all {
    foreground' = 0,
    background' = 0,
    waiters' = List(),
    reqs' = REQUESTS.mapBy(r => { status: "new", lane: "background", width: 1 }),
    bgArrivals' = List(),
    bgStarts' = List(),
    lastBgWidth' = 0,
    fgAtLastBgStart' = 0,
  }

  pure def headOf(ws: List[Waiter]): Waiter = if (FIFO) ws[0] else ws[ws.length() - 1]
  pure def restOf(ws: List[Waiter]): List[Waiter] =
    if (FIFO) ws.slice(1, ws.length()) else ws.slice(0, ws.length() - 1)

  type Resume = { bg: int, ws: List[Waiter], starts: List[int], lastWidth: int, reqs: int -> Req }

  // `resumeWaiting()`: the loop runs at most once per waiter.
  pure def resume(fg: int, s0: Resume): Resume =
    REQUESTS.fold(s0, (s, _) =>
      if ((not(GATE_FOREGROUND) or fg == 0) and s.ws.length() > 0
          and (not(GATE_WIDTH) or s.bg < headOf(s.ws).width)) {
        val first = headOf(s.ws)
        {
          bg: s.bg + 1,
          ws: restOf(s.ws),
          starts: s.starts.append(first.id),
          lastWidth: first.width,
          reqs: s.reqs.set(first.id, { ...s.reqs.get(first.id), status: "running" }),
        }
      } else s)

  action arrive(r: int, lane: str, w: int): bool = all {
    reqs.get(r).status == "new",
    if (lane == "foreground") all {
      foreground' = foreground + 1,
      reqs' = reqs.set(r, { status: "running", lane: lane, width: 1 }),
      background' = background, waiters' = waiters, bgArrivals' = bgArrivals, bgStarts' = bgStarts,
      lastBgWidth' = lastBgWidth, fgAtLastBgStart' = fgAtLastBgStart,
    } else if (waiters.length() == 0 and (not(GATE_FOREGROUND) or foreground == 0)
               and (not(GATE_WIDTH) or background < w)) all {
      background' = background + 1,
      reqs' = reqs.set(r, { status: "running", lane: lane, width: w }),
      bgArrivals' = bgArrivals.append(r),
      bgStarts' = bgStarts.append(r),
      lastBgWidth' = w,
      fgAtLastBgStart' = foreground,
      foreground' = foreground, waiters' = waiters,
    } else all {
      waiters' = waiters.append({ id: r, width: w }),
      reqs' = reqs.set(r, { status: "waiting", lane: lane, width: w }),
      bgArrivals' = bgArrivals.append(r),
      foreground' = foreground, background' = background, bgStarts' = bgStarts,
      lastBgWidth' = lastBgWidth, fgAtLastBgStart' = fgAtLastBgStart,
    },
  }

  action finish(r: int): bool = {
    val req = reqs.get(r)
    val fg = if (req.lane == "foreground") max0(foreground - 1) else foreground
    val bg = if (req.lane == "background") max0(background - 1) else background
    val done = reqs.set(r, { ...req, status: "done" })
    val resumes = req.lane == "background" or RESUME_ON_FOREGROUND_FINISH
    val unchanged = { bg: bg, ws: waiters, starts: bgStarts, lastWidth: lastBgWidth, reqs: done }
    val s = if (resumes) resume(fg, unchanged) else unchanged
    val startedAny = s.starts.length() > bgStarts.length()
    all {
      req.status == "running",
      foreground' = fg,
      background' = s.bg,
      waiters' = s.ws,
      reqs' = s.reqs,
      bgArrivals' = bgArrivals,
      bgStarts' = s.starts,
      lastBgWidth' = s.lastWidth,
      fgAtLastBgStart' = if (startedAny) fg else fgAtLastBgStart,
    }
  }

  pure def max0(n: int): int = if (n < 0) 0 else n

  action stutter: bool = all {
    foreground' = foreground, background' = background, waiters' = waiters, reqs' = reqs,
    bgArrivals' = bgArrivals, bgStarts' = bgStarts, lastBgWidth' = lastBgWidth,
    fgAtLastBgStart' = fgAtLastBgStart,
  }

  action step = any {
    nondet r = REQUESTS.oneOf()
    nondet lane = LANES.oneOf()
    nondet w = WIDTHS.oneOf()
    any { arrive(r, lane, w), finish(r) },
    stutter,
  }

  // A background request never gets a slot while a foreground request is in flight.
  val noBackgroundStartDuringForeground = fgAtLastBgStart == 0

  // A width-w background request starts only while fewer than w background requests are in flight,
  // so the background count never exceeds the width of the background request that started last
  // (with width 1 everywhere: at most one background request at a time).
  val backgroundWithinWidth = background <= lastBgWidth

  // Background requests get slots in the order they called `start`.
  val fifoBackground =
    bgStarts.length() <= bgArrivals.length()
    and bgStarts.indices().forall(i => bgStarts[i] == bgArrivals[i])

  // Default-width work runs one request at a time: a width-1 request starts only while no background
  // request is in flight, so at most one width-1 background request is ever in flight.
  val oneNarrowAtATime =
    REQUESTS.filter(r => reqs.get(r).status == "running" and reqs.get(r).lane == "background"
      and reqs.get(r).width == 1).size() <= 1

  // No waiter is stranded: while no foreground request runs, the head of the queue waits only because
  // its width is taken by background requests that will finish and release it.
  val noStrandedWaiter =
    not(foreground == 0 and waiters.length() > 0) or background >= waiters[0].width

  // NOT guaranteed (documents a limitation; fails on every module): a width-1 request can be in
  // flight next to others, because a later wider request is admitted while it runs (width-1 request
  // running, width-2 request arrives: 1 < 2, so it starts).
  val backgroundWithinEveryWidth =
    REQUESTS.forall(r => not(reqs.get(r).status == "running" and reqs.get(r).lane == "background")
      or background <= reqs.get(r).width)
}

// Mutation: waiters resume newest first.
module LifoQueue {
  pure val GATE_FOREGROUND = true
  pure val GATE_WIDTH = true
  pure val FIFO = false
  pure val RESUME_ON_FOREGROUND_FINISH = true

  pure val REQUESTS = 1.to(4)
  pure val WIDTHS = Set(1, 2)
  pure val LANES = Set("foreground", "background")

  type Waiter = { id: int, width: int }
  type Req = { status: str, lane: str, width: int }

  var foreground: int
  var background: int
  var waiters: List[Waiter]
  var reqs: int -> Req
  var bgArrivals: List[int]
  var bgStarts: List[int]
  var lastBgWidth: int
  var fgAtLastBgStart: int

  action init = all {
    foreground' = 0,
    background' = 0,
    waiters' = List(),
    reqs' = REQUESTS.mapBy(r => { status: "new", lane: "background", width: 1 }),
    bgArrivals' = List(),
    bgStarts' = List(),
    lastBgWidth' = 0,
    fgAtLastBgStart' = 0,
  }

  pure def headOf(ws: List[Waiter]): Waiter = if (FIFO) ws[0] else ws[ws.length() - 1]
  pure def restOf(ws: List[Waiter]): List[Waiter] =
    if (FIFO) ws.slice(1, ws.length()) else ws.slice(0, ws.length() - 1)

  type Resume = { bg: int, ws: List[Waiter], starts: List[int], lastWidth: int, reqs: int -> Req }

  // `resumeWaiting()`: the loop runs at most once per waiter.
  pure def resume(fg: int, s0: Resume): Resume =
    REQUESTS.fold(s0, (s, _) =>
      if ((not(GATE_FOREGROUND) or fg == 0) and s.ws.length() > 0
          and (not(GATE_WIDTH) or s.bg < headOf(s.ws).width)) {
        val first = headOf(s.ws)
        {
          bg: s.bg + 1,
          ws: restOf(s.ws),
          starts: s.starts.append(first.id),
          lastWidth: first.width,
          reqs: s.reqs.set(first.id, { ...s.reqs.get(first.id), status: "running" }),
        }
      } else s)

  action arrive(r: int, lane: str, w: int): bool = all {
    reqs.get(r).status == "new",
    if (lane == "foreground") all {
      foreground' = foreground + 1,
      reqs' = reqs.set(r, { status: "running", lane: lane, width: 1 }),
      background' = background, waiters' = waiters, bgArrivals' = bgArrivals, bgStarts' = bgStarts,
      lastBgWidth' = lastBgWidth, fgAtLastBgStart' = fgAtLastBgStart,
    } else if (waiters.length() == 0 and (not(GATE_FOREGROUND) or foreground == 0)
               and (not(GATE_WIDTH) or background < w)) all {
      background' = background + 1,
      reqs' = reqs.set(r, { status: "running", lane: lane, width: w }),
      bgArrivals' = bgArrivals.append(r),
      bgStarts' = bgStarts.append(r),
      lastBgWidth' = w,
      fgAtLastBgStart' = foreground,
      foreground' = foreground, waiters' = waiters,
    } else all {
      waiters' = waiters.append({ id: r, width: w }),
      reqs' = reqs.set(r, { status: "waiting", lane: lane, width: w }),
      bgArrivals' = bgArrivals.append(r),
      foreground' = foreground, background' = background, bgStarts' = bgStarts,
      lastBgWidth' = lastBgWidth, fgAtLastBgStart' = fgAtLastBgStart,
    },
  }

  action finish(r: int): bool = {
    val req = reqs.get(r)
    val fg = if (req.lane == "foreground") max0(foreground - 1) else foreground
    val bg = if (req.lane == "background") max0(background - 1) else background
    val done = reqs.set(r, { ...req, status: "done" })
    val resumes = req.lane == "background" or RESUME_ON_FOREGROUND_FINISH
    val unchanged = { bg: bg, ws: waiters, starts: bgStarts, lastWidth: lastBgWidth, reqs: done }
    val s = if (resumes) resume(fg, unchanged) else unchanged
    val startedAny = s.starts.length() > bgStarts.length()
    all {
      req.status == "running",
      foreground' = fg,
      background' = s.bg,
      waiters' = s.ws,
      reqs' = s.reqs,
      bgArrivals' = bgArrivals,
      bgStarts' = s.starts,
      lastBgWidth' = s.lastWidth,
      fgAtLastBgStart' = if (startedAny) fg else fgAtLastBgStart,
    }
  }

  pure def max0(n: int): int = if (n < 0) 0 else n

  action stutter: bool = all {
    foreground' = foreground, background' = background, waiters' = waiters, reqs' = reqs,
    bgArrivals' = bgArrivals, bgStarts' = bgStarts, lastBgWidth' = lastBgWidth,
    fgAtLastBgStart' = fgAtLastBgStart,
  }

  action step = any {
    nondet r = REQUESTS.oneOf()
    nondet lane = LANES.oneOf()
    nondet w = WIDTHS.oneOf()
    any { arrive(r, lane, w), finish(r) },
    stutter,
  }

  // A background request never gets a slot while a foreground request is in flight.
  val noBackgroundStartDuringForeground = fgAtLastBgStart == 0

  // A width-w background request starts only while fewer than w background requests are in flight,
  // so the background count never exceeds the width of the background request that started last
  // (with width 1 everywhere: at most one background request at a time).
  val backgroundWithinWidth = background <= lastBgWidth

  // Background requests get slots in the order they called `start`.
  val fifoBackground =
    bgStarts.length() <= bgArrivals.length()
    and bgStarts.indices().forall(i => bgStarts[i] == bgArrivals[i])

  // Default-width work runs one request at a time: a width-1 request starts only while no background
  // request is in flight, so at most one width-1 background request is ever in flight.
  val oneNarrowAtATime =
    REQUESTS.filter(r => reqs.get(r).status == "running" and reqs.get(r).lane == "background"
      and reqs.get(r).width == 1).size() <= 1

  // No waiter is stranded: while no foreground request runs, the head of the queue waits only because
  // its width is taken by background requests that will finish and release it.
  val noStrandedWaiter =
    not(foreground == 0 and waiters.length() > 0) or background >= waiters[0].width

  // NOT guaranteed (documents a limitation; fails on every module): a width-1 request can be in
  // flight next to others, because a later wider request is admitted while it runs (width-1 request
  // running, width-2 request arrives: 1 < 2, so it starts).
  val backgroundWithinEveryWidth =
    REQUESTS.forall(r => not(reqs.get(r).status == "running" and reqs.get(r).lane == "background")
      or background <= reqs.get(r).width)
}

// Mutation: only a finishing background request resumes waiters.
module NoResumeOnForegroundFinish {
  pure val GATE_FOREGROUND = true
  pure val GATE_WIDTH = true
  pure val FIFO = true
  pure val RESUME_ON_FOREGROUND_FINISH = false

  pure val REQUESTS = 1.to(4)
  pure val WIDTHS = Set(1, 2)
  pure val LANES = Set("foreground", "background")

  type Waiter = { id: int, width: int }
  type Req = { status: str, lane: str, width: int }

  var foreground: int
  var background: int
  var waiters: List[Waiter]
  var reqs: int -> Req
  var bgArrivals: List[int]
  var bgStarts: List[int]
  var lastBgWidth: int
  var fgAtLastBgStart: int

  action init = all {
    foreground' = 0,
    background' = 0,
    waiters' = List(),
    reqs' = REQUESTS.mapBy(r => { status: "new", lane: "background", width: 1 }),
    bgArrivals' = List(),
    bgStarts' = List(),
    lastBgWidth' = 0,
    fgAtLastBgStart' = 0,
  }

  pure def headOf(ws: List[Waiter]): Waiter = if (FIFO) ws[0] else ws[ws.length() - 1]
  pure def restOf(ws: List[Waiter]): List[Waiter] =
    if (FIFO) ws.slice(1, ws.length()) else ws.slice(0, ws.length() - 1)

  type Resume = { bg: int, ws: List[Waiter], starts: List[int], lastWidth: int, reqs: int -> Req }

  // `resumeWaiting()`: the loop runs at most once per waiter.
  pure def resume(fg: int, s0: Resume): Resume =
    REQUESTS.fold(s0, (s, _) =>
      if ((not(GATE_FOREGROUND) or fg == 0) and s.ws.length() > 0
          and (not(GATE_WIDTH) or s.bg < headOf(s.ws).width)) {
        val first = headOf(s.ws)
        {
          bg: s.bg + 1,
          ws: restOf(s.ws),
          starts: s.starts.append(first.id),
          lastWidth: first.width,
          reqs: s.reqs.set(first.id, { ...s.reqs.get(first.id), status: "running" }),
        }
      } else s)

  action arrive(r: int, lane: str, w: int): bool = all {
    reqs.get(r).status == "new",
    if (lane == "foreground") all {
      foreground' = foreground + 1,
      reqs' = reqs.set(r, { status: "running", lane: lane, width: 1 }),
      background' = background, waiters' = waiters, bgArrivals' = bgArrivals, bgStarts' = bgStarts,
      lastBgWidth' = lastBgWidth, fgAtLastBgStart' = fgAtLastBgStart,
    } else if (waiters.length() == 0 and (not(GATE_FOREGROUND) or foreground == 0)
               and (not(GATE_WIDTH) or background < w)) all {
      background' = background + 1,
      reqs' = reqs.set(r, { status: "running", lane: lane, width: w }),
      bgArrivals' = bgArrivals.append(r),
      bgStarts' = bgStarts.append(r),
      lastBgWidth' = w,
      fgAtLastBgStart' = foreground,
      foreground' = foreground, waiters' = waiters,
    } else all {
      waiters' = waiters.append({ id: r, width: w }),
      reqs' = reqs.set(r, { status: "waiting", lane: lane, width: w }),
      bgArrivals' = bgArrivals.append(r),
      foreground' = foreground, background' = background, bgStarts' = bgStarts,
      lastBgWidth' = lastBgWidth, fgAtLastBgStart' = fgAtLastBgStart,
    },
  }

  action finish(r: int): bool = {
    val req = reqs.get(r)
    val fg = if (req.lane == "foreground") max0(foreground - 1) else foreground
    val bg = if (req.lane == "background") max0(background - 1) else background
    val done = reqs.set(r, { ...req, status: "done" })
    val resumes = req.lane == "background" or RESUME_ON_FOREGROUND_FINISH
    val unchanged = { bg: bg, ws: waiters, starts: bgStarts, lastWidth: lastBgWidth, reqs: done }
    val s = if (resumes) resume(fg, unchanged) else unchanged
    val startedAny = s.starts.length() > bgStarts.length()
    all {
      req.status == "running",
      foreground' = fg,
      background' = s.bg,
      waiters' = s.ws,
      reqs' = s.reqs,
      bgArrivals' = bgArrivals,
      bgStarts' = s.starts,
      lastBgWidth' = s.lastWidth,
      fgAtLastBgStart' = if (startedAny) fg else fgAtLastBgStart,
    }
  }

  pure def max0(n: int): int = if (n < 0) 0 else n

  action stutter: bool = all {
    foreground' = foreground, background' = background, waiters' = waiters, reqs' = reqs,
    bgArrivals' = bgArrivals, bgStarts' = bgStarts, lastBgWidth' = lastBgWidth,
    fgAtLastBgStart' = fgAtLastBgStart,
  }

  action step = any {
    nondet r = REQUESTS.oneOf()
    nondet lane = LANES.oneOf()
    nondet w = WIDTHS.oneOf()
    any { arrive(r, lane, w), finish(r) },
    stutter,
  }

  // A background request never gets a slot while a foreground request is in flight.
  val noBackgroundStartDuringForeground = fgAtLastBgStart == 0

  // A width-w background request starts only while fewer than w background requests are in flight,
  // so the background count never exceeds the width of the background request that started last
  // (with width 1 everywhere: at most one background request at a time).
  val backgroundWithinWidth = background <= lastBgWidth

  // Background requests get slots in the order they called `start`.
  val fifoBackground =
    bgStarts.length() <= bgArrivals.length()
    and bgStarts.indices().forall(i => bgStarts[i] == bgArrivals[i])

  // Default-width work runs one request at a time: a width-1 request starts only while no background
  // request is in flight, so at most one width-1 background request is ever in flight.
  val oneNarrowAtATime =
    REQUESTS.filter(r => reqs.get(r).status == "running" and reqs.get(r).lane == "background"
      and reqs.get(r).width == 1).size() <= 1

  // No waiter is stranded: while no foreground request runs, the head of the queue waits only because
  // its width is taken by background requests that will finish and release it.
  val noStrandedWaiter =
    not(foreground == 0 and waiters.length() > 0) or background >= waiters[0].width

  // NOT guaranteed (documents a limitation; fails on every module): a width-1 request can be in
  // flight next to others, because a later wider request is admitted while it runs (width-1 request
  // running, width-2 request arrives: 1 < 2, so it starts).
  val backgroundWithinEveryWidth =
    REQUESTS.forall(r => not(reqs.get(r).status == "running" and reqs.get(r).lane == "background")
      or background <= reqs.get(r).width)
}
