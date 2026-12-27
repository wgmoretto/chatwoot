<script setup>
import { computed, ref, watch } from 'vue';
import { useRoute } from 'vue-router';
import ReportsAPI from 'dashboard/api/reports';
import { useAdmin } from 'dashboard/composables/useAdmin';
import { useCaptain } from 'dashboard/composables/useCaptain';
import SupportInsightsAI from './SupportInsightsAI.vue';
import ReportHeader from './components/ReportHeader.vue';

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
  };
  const topics = {};
  selected.value.forEach(row => {
    Object.keys(result).forEach(key => {
      result[key] += row[key];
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
</script>

<template>
  <ReportHeader
    :header-title="$t('SUPPORT_INSIGHTS.TITLE')"
    :header-description="$t('SUPPORT_INSIGHTS.DESCRIPTION')"
  />
  <div class="flex flex-wrap gap-3 mb-5">
    <select
      v-model="days"
      class="w-auto mb-0"
      :aria-label="$t('SUPPORT_INSIGHTS.PERIOD', { days })"
    >
      <option v-for="n in [7, 30]" :key="n" :value="n">
        {{ $t('SUPPORT_INSIGHTS.PERIOD', { days: n }) }}
      </option>
    </select>
    <select
      v-model="inbox"
      class="w-auto max-w-full mb-0"
      :aria-label="$t('SUPPORT_INSIGHTS.INBOX')"
    >
      <option :value="null">{{ $t('SUPPORT_INSIGHTS.ALL') }}</option>
      <option v-for="row in reports" :key="row.id" :value="row.id">
        {{ row.name }}
      </option>
    </select>
  </div>
  <p v-if="loading" role="status">{{ $t('REPORT.LOADING_CHART') }}</p>
  <p v-else-if="failed" role="alert">{{ $t('REPORT.DATA_FETCHING_FAILED') }}</p>
  <p v-else-if="!summary.total">{{ $t('SUPPORT_INSIGHTS.EMPTY') }}</p>
  <div v-else class="space-y-5 text-n-slate-12">
    <p v-if="selected.some(row => row.limited)" class="text-sm text-n-slate-11">
      {{ $t('SUPPORT_INSIGHTS.LIMIT') }}
    </p>
    <dl class="grid grid-cols-2 gap-3 lg:grid-cols-4">
      <div
        v-for="(value, key) in {
          TOTAL: summary.total,
          UNANSWERED: summary.unanswered,
          WAIT: summary.answered
            ? $t('SUPPORT_INSIGHTS.MINUTES', {
                count: +(summary.wait_seconds / summary.answered / 60).toFixed(
                  1
                ),
              })
            : '—',
          FOLLOWUP: summary.customer_last,
        }"
        :key="key"
        class="p-4 border rounded-xl border-n-weak bg-n-solid-1"
      >
        <dt class="text-sm text-n-slate-11">
          {{ $t('SUPPORT_INSIGHTS.' + key) }}
        </dt>
        <dd class="mt-1 text-2xl font-semibold">{{ value }}</dd>
      </div>
    </dl>
    <SupportInsightsAI
      v-if="isAdmin && captainTasksEnabled"
      :key="inbox"
      :days="days"
      :inbox="inbox"
    />
    <div class="grid gap-4 md:grid-cols-2">
      <section class="p-5 border rounded-xl border-n-weak bg-n-solid-1">
        <h2 class="mb-4 text-base font-semibold">
          {{ $t('SUPPORT_INSIGHTS.ISSUES') }}
        </h2>
        <div
          v-for="[topic, count] in summary.topics"
          :key="topic"
          class="flex justify-between gap-3 py-2 text-sm border-b border-n-weak"
        >
          <span>{{ $t('SUPPORT_INSIGHTS.TOPICS.' + topic) }}</span>
          <strong>{{ count }}</strong>
        </div>
        <h3 class="mt-5 text-sm font-medium">
          {{ $t('SUPPORT_INSIGHTS.GUIDED') }}
        </h3>
        <p class="text-sm text-n-slate-11">
          {{
            $t('SUPPORT_INSIGHTS.RATIO', {
              count: summary.guided,
              total: summary.answered,
            })
          }}
        </p>
      </section>
      <section class="p-5 rounded-xl bg-n-alpha-2">
        <h2 class="mb-4 text-base font-semibold">
          {{ $t('SUPPORT_INSIGHTS.ACTIONS') }}
        </h2>
        <ul class="space-y-3 text-sm list-disc ps-4">
          <li v-if="summary.unanswered">
            {{ $t('SUPPORT_INSIGHTS.QUEUE', { count: summary.unanswered }) }}
          </li>
          <li v-if="summary.customer_last">
            {{
              $t('SUPPORT_INSIGHTS.RETURN', { count: summary.customer_last })
            }}
          </li>
          <li v-if="summary.answered > summary.guided">
            {{
              $t('SUPPORT_INSIGHTS.CLARIFY', {
                count: summary.answered - summary.guided,
              })
            }}
          </li>
          <li v-for="[topic] in summary.topics.slice(0, 2)" :key="topic">
            {{ $t('SUPPORT_INSIGHTS.TIPS.' + topic) }}
          </li>
        </ul>
      </section>
    </div>
    <p class="text-xs text-n-slate-11">{{ $t('SUPPORT_INSIGHTS.METHOD') }}</p>
  </div>
</template>
