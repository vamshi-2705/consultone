/**
 * Ensures demo records (is_demo: true) and production records (is_demo != true)
 * are strictly isolated across queries and analytics.
 */
function demoFilter(isDemo = false) {
  return isDemo ? { is_demo: true } : { is_demo: { $ne: true } };
}

module.exports = { demoFilter };
