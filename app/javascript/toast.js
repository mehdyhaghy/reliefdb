// Flash notice toast: slides in, then hides itself after three seconds.
document.addEventListener('DOMContentLoaded', () => {
  const toast = document.getElementById('toast-notification');
  if (toast) {
    // Show the toast
    setTimeout(() => {
      toast.classList.add('show');
    }, 100);

    // Hide the toast after 3 seconds
    setTimeout(() => {
      toast.classList.remove('show');

      // Remove from DOM after animation completes
      setTimeout(() => {
        toast.remove();
      }, 300);
    }, 3000);
  }
});
