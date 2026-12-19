const screen = document.querySelector('.screen');
const activity = document.querySelector('#activity');
const balance = document.querySelector('#balance');
const spent = document.querySelector('#spent');
const status = document.querySelector('#demo-status');
const steps = [...document.querySelectorAll('[data-step]')];
const categories = ['Rent', 'Lent', 'Split', 'Food'];
const indianRupees = new Intl.NumberFormat('en-IN', {
  style: 'currency', currency: 'INR', maximumFractionDigits: 0
});
const motion = matchMedia('(prefers-reduced-motion: reduce)');
let stage = 0;
let category = 'Rent';
let amount = 850;
let timer;
let frame;

function updateBalance(target) {
  cancelAnimationFrame(frame);
  const from = amount;
  const start = performance.now();
  function draw(now) {
    const progress = motion.matches ? 1 : Math.min((now - start) / 550, 1);
    amount = Math.round(from + (target - from) * (1 - (1 - progress) ** 3));
    balance.textContent = indianRupees.format(amount);
    if (progress < 1) frame = requestAnimationFrame(draw);
  }
  draw(start);
}

function show(next, moveFocus = false) {
  clearTimeout(timer);
  stage = next;
  screen.dataset.scene = stage;
  steps.forEach((step, index) => {
    if (index === stage) step.setAttribute('aria-current', 'step');
    else step.removeAttribute('aria-current');
  });
  updateBalance(stage === 3 ? 800 : 850);
  spent.textContent = stage === 3 ? '₹500' : '₹0';
  const descriptions = [
    'Start with a sample UPI payment.',
    'Tabcut caught the text through Shortcuts.',
    'New amount. Tabcut asks what this payment was.',
    'Saved. Your daily budget has updated.'
  ];
  const scenes = [
    '<span class="label">UPI PAYMENT</span><h3>₹500 to Rahul</h3><p>Rahul’s ₹15,000 rent has a monthly pattern. What if you pay ₹500?</p><button data-action="pay" type="button">Simulate payment ↗</button>',
    '<span class="label">BANK SMS · NOW</span><h3>Payment caught</h3><p>₹500 to Rahul is a different amount from the usual ₹15,000 rent.</p><button data-action="review" type="button">Review payment →</button>',
    '<span class="label">NEEDS YOUR TOUCH</span><h3>₹500 to Rahul</h3><p>What was this?</p><div class="categories">' +
      categories.map(value => '<button type="button" data-category="' + value + '">' + value + '</button>').join('') + '</div>',
    '<span class="label">✓ PAYMENT SORTED</span><h3>Rahul · ' + category + '</h3><p>Saved as ' + category + '. A different amount or timing may need review.</p><button data-action="reset" type="button">↻ Run it again</button>'
  ];
  status.textContent = descriptions[stage];
  activity.innerHTML = '<div class="phone-card">' + scenes[stage] + '</div>';
  if (moveFocus) activity.querySelector('button')?.focus({preventScroll: true});
}

function pay() {
  show(1, true);
  if (!motion.matches) {
    timer = setTimeout(() => {
      show(2, activity.contains(document.activeElement));
    }, 1800);
  }
}

document.querySelectorAll('[data-start]').forEach(link => {
  link.addEventListener('click', pay);
});
steps.forEach(step => step.addEventListener('click', () => show(Number(step.dataset.step))));
activity.addEventListener('click', event => {
  const button = event.target.closest('button');
  if (!button) return;
  if (button.dataset.action === 'pay') pay();
  if (button.dataset.action === 'review') show(2, true);
  if (button.dataset.action === 'reset') show(0, true);
  if (categories.includes(button.dataset.category)) {
    category = button.dataset.category;
    show(3, true);
  }
});
show(0);
