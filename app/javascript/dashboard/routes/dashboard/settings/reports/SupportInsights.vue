<script setup>
import { computed, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import report from 'dashboard/i18n/locale/pt_BR/report.json';
import { useRoute } from 'vue-router';
import ReportsAPI from 'dashboard/api/reports';
import { useAdmin } from 'dashboard/composables/useAdmin';
import { useCaptain } from 'dashboard/composables/useCaptain';
import SupportInsightsAI from './SupportInsightsAI.vue';
import ReportHeader from './components/ReportHeader.vue';

const { t } = useI18n({
  useScope: 'local',
  inheritLocale: false,
  locale: 'pt_BR',
  messages: { pt_BR: report },
});
const { isAdmin } = useAdmin();
const { captainTasksEnabled } = useCaptain();
const route = useRoute();
const days = ref(7);
const inbox = ref(null);
const reports = ref([]);
const loading = ref(false);
const failed = ref(false);

watch(
  [days, () => route.params.accountId],
  async (_, __, onCleanup) => {
    let active = true;
    onCleanup(() => {
      active = false;
    });
    loading.value = true;
    failed.value = false;
    reports.value = [];
    inbox.value = null;
    try {
      const { data } = await ReportsAPI.getSupportInsights(days.value);
      if (active) reports.value = data;
    } catch {
      if (active) failed.value = true;
    } finally {
      if (active) loading.value = false;
    }
  },
  { immediate: true }
);

const selected = computed(() =>
  reports.value.filter(row => inbox.value === null || row.id === inbox.value)
);

const summary = computed(() => {
  const result = {
    total: 0,
    answered: 0,
    wait_seconds: 0,
    customer_last: 0,
    guided: 0,
    csat_total: 0,
    csat_positive: 0,
  };
  const topics = {};
  selected.value.forEach(row => {
    Object.keys(result).forEach(key => {
      result[key] += row[key] ?? 0;
    });
    Object.entries(row.topics).forEach(([key, count]) => {
      topics[key] = (topics[key] || 0) + count;
    });
  });
  return {
    ...result,
    unanswered: result.total - result.answered,
    topics: Object.entries(topics).sort((a, b) => b[1] - a[1]),
  };
});
const percent = (part, total) =>
  (part / total).toLocaleString('pt-BR', {
    style: 'percent',
    maximumFractionDigits: 1,
  });

const averageWait = computed(() => {
  const { answered, wait_seconds: seconds } = summary.value;
  if (!answered) return '—';
  const minutes = Math.round(seconds / answered / 60);
  if (!minutes) return '< 1 min';
  if (minutes < 60) return `${minutes} min`;
  return `${Math.floor(minutes / 60)} h ${minutes % 60} min`;
});
</script>

<template>
  <ReportHeader
    :header-title="t('SUPPORT_INSIGHTS.TITLE')"
    :header-description="t('SUPPORT_INSIGHTS.DESCRIPTION')"
  />
  <div class="flex flex-wrap gap-3 mb-5">
    <select
      v-model="days"
      class="w-auto max-w-full px-3 py-2 mb-0 text-sm border rounded-lg bg-n-solid-1 text-n-slate-12 border-n-weak"
      :aria-label="t('SUPPORT_INSIGHTS.PERIOD', { days })"
    >
      <option v-for="n in [7, 30]" :key="n" :value="n">
        {{ t('SUPPORT_INSIGHTS.PERIOD', { days: n }) }}
      </option>
    </select>
    <select
      v-model="inbox"
      class="w-auto max-w-full px-3 py-2 mb-0 text-sm border rounded-lg bg-n-solid-1 text-n-slate-12 border-n-weak"
      :aria-label="t('SUPPORT_INSIGHTS.INBOX')"
    >
      <option :value="null">{{ t('SUPPORT_INSIGHTS.ALL') }}</option>
      <option v-for="row in reports" :key="row.id" :value="row.id">
        {{ row.name }}
      </option>
    </select>
  </div>
  <p v-if="loading" role="status">{{ t('REPORT.LOADING_CHART') }}</p>
  <p v-else-if="failed" role="alert">{{ t('REPORT.DATA_FETCHING_FAILED') }}</p>
  <p v-else-if="!summary.total">{{ t('SUPPORT_INSIGHTS.EMPTY') }}</p>
  <div v-else class="space-y-5 text-n-slate-12">
    <p v-if="selected.some(row => row.limited)" class="text-sm text-n-slate-11">
      {{ t('SUPPORT_INSIGHTS.LIMIT') }}
    </p>
    <dl class="grid grid-cols-2 gap-3 lg:grid-cols-5">
      <div
        v-for="(value, key) in {
          TOTAL: summary.total,
          UNANSWERED: summary.unanswered,
          WAIT: averageWait,
          FOLLOWUP: summary.customer_last,
        }"
        :key="key"
        class="p-4 border rounded-xl border-n-weak bg-n-solid-1"
      >
        <dt class="text-sm text-n-slate-11">
          {{ t('SUPPORT_INSIGHTS.' + key) }}
        </dt>
        <dd class="mt-1 text-xl font-semibold sm:text-2xl tabular-nums">
          {{ value }}
        </dd>
      </div>
      <div
        class="col-span-2 p-4 border rounded-xl border-n-weak bg-n-solid-1 lg:col-span-1"
      >
        <dt class="text-sm text-n-slate-11">
          {{ t('SUPPORT_INSIGHTS.CSAT') }}
        </dt>
        <dd
          v-if="summary.csat_total"
          class="mt-1 text-xl font-semibold sm:text-2xl tabular-nums"
        >
          {{ percent(summary.csat_positive, summary.csat_total) }}
          <span class="block text-xs font-normal text-n-slate-11">{{
            t('SUPPORT_INSIGHTS.SURVEYS', summary)
          }}</span>
        </dd>
        <dd v-else class="mt-1 text-sm">
          {{ t('SUPPORT_INSIGHTS.NO_SURVEYS') }}
        </dd>
      </div>
    </dl>
    <SupportInsightsAI
      v-if="isAdmin && captainTasksEnabled"
      :key="inbox"
      :days="days"
      :inbox="inbox"
    />
    <div class="grid items-start gap-4 md:grid-cols-2">
      <section class="p-5 border rounded-xl border-n-weak bg-n-solid-1">
        <h2 class="mb-4 text-base font-semibold">
          {{ t('SUPPORT_INSIGHTS.ISSUES') }}
        </h2>
        <div
          v-for="[topic, count] in summary.topics"
          :key="topic"
          class="py-1.5 space-y-1 text-sm"
        >
          <div class="flex justify-between gap-2">
            <span>{{ t('SUPPORT_INSIGHTS.TOPICS.' + topic) }}</span>
            <span class="shrink-0 tabular-nums">
              {{
                t('SUPPORT_INSIGHTS.TOPIC_RATE', {
                  count,
                  rate: percent(count, summary.total),
                })
              }}
            </span>
          </div>
          <svg aria-hidden="true" class="w-full h-2 rounded-full bg-n-alpha-2">
            <rect
              height="100%"
              rx="4"
              :width="(100 * count) / summary.total + '%'"
              fill="currentColor"
              :class="topic === 'other' ? 'text-n-slate-9' : 'text-n-blue-9'"
            />
          </svg>
        </div>
        <p class="mt-4 text-xs text-n-slate-11">
          {{ t('SUPPORT_INSIGHTS.METHOD') }}
        </p>
      </section>
      <div class="min-w-0 space-y-4">
        <section class="p-5 border rounded-xl border-n-weak bg-n-solid-1">
          <h2 class="text-base font-semibold">
            {{ t('SUPPORT_INSIGHTS.COVERAGE') }}
          </h2>
          <div class="flex flex-wrap items-center gap-4 py-4">
            <div class="relative size-24">
              <svg
                viewBox="0 0 100 100"
                class="size-full -rotate-90"
                aria-hidden="true"
              >
                <circle
                  cx="50"
                  cy="50"
                  r="43"
                  stroke-width="10"
                  fill="none"
                  stroke="currentColor"
                  class="text-n-alpha-2"
                />
                <circle
                  cx="50"
                  cy="50"
                  r="43"
                  stroke-width="10"
                  fill="none"
                  stroke="currentColor"
                  class="text-n-teal-9"
                  pathLength="100"
                  :stroke-dasharray="
                    (100 * summary.answered) / summary.total + ' 100'
                  "
                />
              </svg>
              <strong class="absolute inset-0 grid place-items-center">{{
                percent(summary.answered, summary.total)
              }}</strong>
            </div>
            <div class="text-sm">
              <p class="mb-1">{{ t('SUPPORT_INSIGHTS.ANSWERED') }}</p>
              <strong>{{ t('SUPPORT_INSIGHTS.CHANNEL_RATE', summary) }}</strong>
            </div>
          </div>
          <template v-if="selected.length > 1">
            <div
              v-for="row in selected.filter(item => item.total)"
              :key="row.id"
              class="mb-3 text-sm"
            >
              <div class="flex justify-between gap-2 mb-1">
                <span class="break-all">{{ row.name }}</span>
                <span class="shrink-0 tabular-nums">
                  {{
                    t('SUPPORT_INSIGHTS.INBOX_RATE', {
                      answered: row.answered,
                      total: row.total,
                      rate: percent(row.answered, row.total),
                    })
                  }}
                </span>
              </div>
              <svg
                aria-hidden="true"
                class="w-full h-2 rounded-full bg-n-alpha-2"
              >
                <rect
                  height="100%"
                  rx="4"
                  :width="(100 * row.answered) / row.total + '%'"
                  fill="currentColor"
                  class="text-n-teal-9"
                />
              </svg>
            </div>
          </template>
          <h3 class="mt-5 text-sm font-medium">
            {{ t('SUPPORT_INSIGHTS.GUIDED') }}
          </h3>
          <p class="text-sm text-n-slate-11">
            {{
              t('SUPPORT_INSIGHTS.RATIO', {
                count: summary.guided,
                total: summary.answered,
              })
            }}
          </p>
        </section>
        <section class="p-5 rounded-xl bg-n-alpha-2">
          <h2 class="mb-4 text-base font-semibold">
            {{ t('SUPPORT_INSIGHTS.ACTIONS') }}
          </h2>
          <ul class="space-y-3 text-sm list-disc ps-4">
            <li v-if="summary.unanswered">
              {{ t('SUPPORT_INSIGHTS.QUEUE', { count: summary.unanswered }) }}
            </li>
            <li v-if="summary.customer_last">
              {{
                t('SUPPORT_INSIGHTS.RETURN', { count: summary.customer_last })
              }}
            </li>
            <li v-if="summary.answered > summary.guided">
              {{
                t('SUPPORT_INSIGHTS.CLARIFY', {
                  count: summary.answered - summary.guided,
                })
              }}
            </li>
            <li v-for="[topic] in summary.topics.slice(0, 2)" :key="topic">
              {{ t('SUPPORT_INSIGHTS.TIPS.' + topic) }}
            </li>
          </ul>
        </section>
      </div>
    </div>
  </div>
</template>
