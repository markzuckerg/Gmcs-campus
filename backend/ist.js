/**
 * Shared IST helpers used by Cloud Functions and unit tests.
 * Week keys must match RitualsAndQuizService.currentWeekKey on the Flutter client.
 */

function istDate(date = new Date()) {
  return new Date(date.getTime() + 5.5 * 60 * 60 * 1000);
}

function istDateKey(date = new Date()) {
  return istDate(date).toISOString().slice(0, 10);
}

function istWeekKey(date = new Date()) {
  const istNow = istDate(date);
  const year = istNow.getUTCFullYear();
  const dayOfYear =
    Math.floor(
      (istNow - new Date(Date.UTC(year, 0, 1))) / 86400000
    ) + 1;
  const weekday = istNow.getUTCDay() || 7; // Monday=1 ... Sunday=7
  const isoWeek = Math.max(
    1,
    Math.min(53, Math.floor((dayOfYear - weekday + 10) / 7))
  );
  return `${year}-W${String(isoWeek).padStart(2, "0")}`;
}

function isAfterHoursOpenIst(date = new Date()) {
  const ist = istDate(date);
  const hour = ist.getUTCHours();
  return hour >= 22 || hour < 4;
}

module.exports = {
  istDate,
  istDateKey,
  istWeekKey,
  isAfterHoursOpenIst,
};
