import {test} from "node:test"
import assert from "node:assert/strict"
import {dripFrames, pickTip, readTips, splash} from "./drips.js"

const seeded = (seed = 1) => () => {
  seed = (seed * 16807) % 2147483647
  return (seed - 1) / 2147483646
}

const TIPS = [{x: 20, y: 30}, {x: 300, y: 50}, {x: 650, y: 40}]

test("picks a tip that is on screen, repeating the row every tile", () => {
  const rand = seeded()
  const picks = Array.from({length: 200}, () => pickTip(TIPS, 720, 1000, rand))
  assert.ok(picks.every((p) => p.x >= 0 && p.x <= 1000), "all on screen")
  assert.ok(picks.some((p) => p.x === 740), "reaches into the second tile")
  assert.ok(picks.every((p) => TIPS.some((t) => t.y === p.y)), "hangs from a tip")
})

// How far down a frame puts the drop, from its transform.
const drop = (frame) => Number(frame.transform.match(/translateY\((-?[\d.]+)px\)/)[1])

test("a drop forms on the tip, falls to the floor and fades a bit as it goes", () => {
  const {keyframes} = dripFrames(600)
  assert.equal(drop(keyframes[0]), 0)
  assert.equal(drop(keyframes.at(-1)), 600)
  const landed = keyframes.find((f) => drop(f) === 600)
  assert.equal(keyframes[0].opacity, 1)
  assert.ok(landed.opacity < 0.8 && landed.opacity > 0.4, `${landed.opacity} on landing`)
})

test("a drop pops when it hits the floor: it bursts and is gone, with no bounce", () => {
  const {keyframes, landAt, duration} = dripFrames(600)
  const first = keyframes.findIndex((f) => drop(f) === 600)
  assert.equal(keyframes[first].offset, landAt / duration, "lands at landAt")
  const after = keyframes.slice(first)
  assert.ok(after.every((f) => drop(f) === 600), "never leaves the floor")
  assert.equal(keyframes.at(-1).opacity, 0, "then is gone")
  assert.ok(duration - landAt < 300, "quickly")
})

test("a pop throws a few splash droplets up and out to both sides, then they fade", () => {
  const drops = splash(seeded(3))
  assert.ok(drops.length >= 3)
  const xs = drops.map(({keyframes}) => keyframes.at(-1).transform)
  assert.ok(xs.some((t) => t.includes("translate(-")), "some go left")
  assert.ok(xs.some((t) => !t.includes("translate(-")), "some go right")
  for (const {keyframes} of drops) {
    assert.equal(keyframes[0].transform, "translate(0px, 0px)")
    const ys = keyframes.map((f) => Number(f.transform.match(/, (-?[\d.]+)px/)[1]))
    assert.ok(Math.min(...ys) < 0, "rises")
    assert.equal(keyframes.at(-1).opacity, 0, "fades")
  }
})

test("a longer fall takes longer, and the frames run in order", () => {
  const short = dripFrames(200)
  const long = dripFrames(800)
  assert.ok(long.duration > short.duration)
  const offsets = long.keyframes.map((f) => f.offset)
  assert.deepEqual(offsets, [...offsets].sort((a, b) => a - b))
  assert.equal(offsets[0], 0)
  assert.equal(offsets.at(-1), 1)
})

test("reads the tips the topbar lists, as x:y pairs", () => {
  assert.deepEqual(readTips("12.5:30 300:48.2"), [{x: 12.5, y: 30}, {x: 300, y: 48.2}])
  assert.deepEqual(readTips(""), [])
  assert.deepEqual(readTips(undefined), [])
})
