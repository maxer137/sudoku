/// Play time that only counts while the player is working on the puzzle.
///
/// Nothing ticks: it just remembers when the current stretch began, and how long the earlier ones
/// took. All times are in milliseconds, from a clock that never jumps, unlike that of the calendar.
#[derive(Debug, Clone, Copy, Default, PartialEq, Eq)]
pub(crate) struct Timer {
    earlier_ms: i64,
    running_since: Option<i64>,
}

impl Timer {
    pub(crate) fn paused_at(elapsed_ms: i64) -> Self {
        Self { earlier_ms: elapsed_ms.max(0), running_since: None }
    }

    pub(crate) fn is_running(self) -> bool {
        self.running_since.is_some()
    }

    pub(crate) fn set_running(&mut self, is_running: bool, now_ms: i64) {
        if is_running {
            self.running_since.get_or_insert(now_ms);
        } else {
            *self = Self::paused_at(self.elapsed_ms(now_ms));
        }
    }

    pub(crate) fn elapsed_ms(self, now_ms: i64) -> i64 {
        self.earlier_ms + self.running_since.map_or(0, |since| (now_ms - since).max(0))
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_new_timer_is_paused_at_zero() {
        let timer = Timer::default();
        assert!(!timer.is_running());
        assert_eq!(timer.elapsed_ms(5_000), 0);
    }

    #[test]
    fn a_running_timer_counts_from_the_start() {
        let mut timer = Timer::default();
        timer.set_running(true, 1_000);
        assert!(timer.is_running());
        assert_eq!(timer.elapsed_ms(3_500), 2_500);
    }

    #[test]
    fn time_does_not_count_while_paused() {
        let mut timer = Timer::default();
        timer.set_running(true, 0);
        timer.set_running(false, 1_000);
        timer.set_running(true, 60_000);
        timer.set_running(false, 62_000);
        assert_eq!(timer.elapsed_ms(1_000_000), 3_000);
    }

    #[test]
    fn starting_or_pausing_twice_changes_nothing() {
        let mut timer = Timer::default();
        timer.set_running(true, 0);
        timer.set_running(true, 500);
        assert_eq!(timer.elapsed_ms(1_000), 1_000);
        timer.set_running(false, 1_000);
        timer.set_running(false, 9_000);
        assert_eq!(timer.elapsed_ms(9_000), 1_000);
    }
}
