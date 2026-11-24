// Opens a popover from an inline element. A real <button popovertarget> would
// do this natively, but buttons lay out as one unbreakable box, so a phrase
// inside running text could not wrap across lines.

const TRIGGER_SELECTOR = '[data-popover-trigger]';

function open(trigger: HTMLElement): void {
  const target = document.getElementById(trigger.dataset.popoverTrigger ?? '');
  if (target && !target.matches(':popover-open')) target.showPopover();
}

export function initPopoverTriggers(root: ParentNode = document): void {
  root.querySelectorAll<HTMLElement>(TRIGGER_SELECTOR).forEach((trigger) => {
    trigger.addEventListener('click', () => open(trigger));
    trigger.addEventListener('keydown', (e) => {
      if (e.key !== 'Enter' && e.key !== ' ') return;
      e.preventDefault();
      open(trigger);
    });
  });
}
