const day = document.querySelector('.day')
const now = document.querySelector('.now')
const label = now.firstElementChild
const blocks = [...document.querySelectorAll('.block')]

function clock(minute) {
  const h = Math.floor(minute / 60), m = String(Math.floor(minute % 60)).padStart(2, '0')
  return `${((h + 11) % 12) + 1}:${m} ${h < 12 ? 'AM' : 'PM'}`
}

function moveNow() {
  const box = day.getBoundingClientRect()
  const room = document.documentElement.scrollHeight - innerHeight
  const share = room > 0 ? Math.min(1, scrollY / room) : 0
  const y = Math.min(box.height - 2, Math.max(40, innerHeight * (0.3 + 0.5 * share) - box.top))
  const block = blocks.findLast(b => b.offsetTop <= y) ?? blocks[0]
  const part = Math.min(1, (y - block.offsetTop) / block.offsetHeight)
  const start = Number(block.dataset.start), end = Number(block.dataset.end)
  now.style.transform = `translateY(${y}px)`
  label.textContent = clock(Math.min(end - 1, start + (end - start) * part))
  now.classList.add('on')
}

let waiting = false
function later() {
  if (waiting) return
  waiting = true
  requestAnimationFrame(() => { waiting = false; moveNow() })
}
addEventListener('scroll', later, { passive: true })
addEventListener('resize', later)
addEventListener('load', later)
moveNow()

const compare = document.querySelector('.compare')
compare.querySelector('input').addEventListener('input', e => compare.style.setProperty('--cut', `${e.target.value}%`))

const demo = document.querySelector('.demo')
const play = demo.querySelector('button')
const arc = demo.querySelector('.arc')
const count = demo.querySelector('.count')
const state = demo.querySelector('.state')
let worked = 0, timer

function show() {
  const over = worked >= 60
  demo.classList.toggle('runs', Boolean(timer))
  demo.classList.toggle('over', over)
  play.setAttribute('aria-label', over ? 'Start a new block' : timer ? 'Pause the timer' : 'Start the timer')
  count.textContent = over ? '1h' : `${worked}m`
  arc.style.strokeDasharray = `${worked / 0.6} 100`
  arc.style.opacity = worked ? 1 : 0
}

function stop(text) {
  clearInterval(timer)
  timer = undefined
  state.textContent = text
}

play.addEventListener('click', () => {
  if (timer) {
    stop('of 1h worked. Paused and saved. Press play to add more.')
  } else {
    if (worked >= 60) worked = 0
    state.textContent = 'of 1h worked. Counting your work time.'
    timer = setInterval(() => {
      worked += 1
      if (worked >= 60) stop('The block is over, so the timer is locked. The next block opens a new one.')
      show()
    }, 1000)
  }
  show()
})

for (const button of document.querySelectorAll('.copy')) {
  button.addEventListener('click', async () => {
    const code = button.parentElement.querySelector('code')
    try {
      await navigator.clipboard.writeText(code.textContent)
      button.textContent = 'Copied'
    } catch {
      getSelection().selectAllChildren(code)
      button.textContent = 'Selected'
    }
    setTimeout(() => { button.textContent = 'Copy' }, 2000)
  })
}

document.querySelector('.intro [data-download]').addEventListener('click', () => {
  setTimeout(() => document.querySelector('#install').scrollIntoView(), 600)
})

const root = document.documentElement
const toggle = document.querySelector('.theme')
const system = matchMedia('(prefers-color-scheme: dark)')

function setTheme(theme) {
  root.dataset.theme = theme
  const name = `Switch to ${theme === 'dark' ? 'light' : 'dark'} mode`
  toggle.ariaLabel = name
  toggle.title = name
  document.querySelector('meta[name="theme-color"]').content = theme === 'dark' ? '#111216' : '#ffffff'
}

setTheme(root.dataset.theme)
toggle.addEventListener('click', () => {
  setTheme(root.dataset.theme === 'dark' ? 'light' : 'dark')
  try { localStorage.setItem('theme', root.dataset.theme) } catch {}
})
system.addEventListener('change', () => {
  let saved = null
  try { saved = localStorage.getItem('theme') } catch {}
  if (!saved) setTheme(system.matches ? 'dark' : 'light')
})
