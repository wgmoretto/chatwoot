<script setup>
import { computed, onMounted, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import CaptainPreferencesAPI from 'dashboard/api/captain/preferences';
import ReportsAPI from 'dashboard/api/reports';
import Button from 'dashboard/components-next/button/Button.vue';

const props = defineProps({
  days: { type: Number, required: true },
  inbox: { type: Number, default: null },
});
const { t } = useI18n({ useScope: 'parent' });
const charts = {
  resolution: {
    confirmed: 'bg-n-teal-9',
    unresolved: 'bg-n-ruby-9',
    pending: 'bg-n-amber-9',
    unknown: 'bg-n-slate-9',
  },
  quality: {
    clear: 'bg-n-teal-9',
    partial: 'bg-n-amber-9',
    missing: 'bg-n-ruby-9',
    uncertain: 'bg-n-slate-9',
  },
};
const features = ref({});
const busy = ref(false);
const error = ref('');
const result = ref(null);
const key = computed(() =>
  props.inbox === null ? 'support_overview' : 'support_inbox'
);
const feature = computed(() => features.value[key.value]);

onMounted(async () => {
  try {
    const { data } = await CaptainPreferencesAPI.get();
    features.value = data.features;
  } catch {
    error.value = t('SUPPORT_INSIGHTS.AI.LOAD_ERROR');
  }
});

async function changeModel(event) {
  const model = event.target.value;
  event.target.value = feature.value.selected;
  busy.value = true;
  error.value = '';
  result.value = null;
  try {
    const { data } = await CaptainPreferencesAPI.updatePreferences({
      captain_models: { [key.value]: model },
    });
    features.value = data.features;
  } catch {
    error.value = t('SUPPORT_INSIGHTS.AI.SAVE_ERROR');
  } finally {
    busy.value = false;
  }
}

async function analyze() {
  busy.value = true;
  error.value = '';
  result.value = null;
  try {
    const { data, status } = await ReportsAPI.analyzeSupport(
      props.days,
      props.inbox
    );
    if (status === 204) error.value = t('SUPPORT_INSIGHTS.AI.EMPTY');
    else result.value = data;
  } catch (e) {
    const { status, data } = e.response || {};
    const reasons = {
      retired: t('SUPPORT_INSIGHTS.AI.RETIRED'),
      credentials: t('SUPPORT_INSIGHTS.AI.CREDENTIALS'),
      quota: t('SUPPORT_INSIGHTS.AI.QUOTA'),
      rate_limit: t('SUPPORT_INSIGHTS.AI.RATE_LIMIT'),
      model_access: t('SUPPORT_INSIGHTS.AI.MODEL_ACCESS'),
      context_length: t('SUPPORT_INSIGHTS.AI.CONTEXT_LENGTH'),
      timeout: t('SUPPORT_INSIGHTS.AI.TIMEOUT'),
      provider: t('SUPPORT_INSIGHTS.AI.PROVIDER'),
    };
    if (status === 424) error.value = t('SUPPORT_INSIGHTS.AI.KEY_ERROR');
    else if (status === 429) error.value = t('SUPPORT_INSIGHTS.AI.LIMIT');
    else if (status === 504) error.value = reasons.timeout;
    else if (status === 403) error.value = t('SUPPORT_INSIGHTS.AI.FORBIDDEN');
    else error.value = reasons[data?.reason] || t('SUPPORT_INSIGHTS.AI.ERROR');
  } finally {
    busy.value = false;
  }
}
</script>

<template>
  <section class="p-4 space-y-3 border rounded-xl border-n-weak bg-n-solid-1">
    <div v-if="feature" class="flex flex-wrap items-center gap-3">
      <label class="flex flex-wrap items-center gap-3 mb-0 text-sm font-medium">
        {{
          inbox === null
            ? t('SUPPORT_INSIGHTS.AI.OVERVIEW')
            : t('SUPPORT_INSIGHTS.AI.INBOX')
        }}
        <select
          class="w-auto max-w-full px-3 py-2 mb-0 text-sm border rounded-lg bg-n-solid-1 text-n-slate-12 border-n-weak"
          :value="feature.selected"
          :disabled="busy"
          @change="changeModel"
        >
          <option
            v-for="model in feature.models"
            :key="model.id"
            :value="model.id"
          >
            {{ model.display_name }}
          </option>
        </select>
      </label>
      <Button
        size="sm"
        :label="t('SUPPORT_INSIGHTS.AI.RUN')"
        :disabled="busy"
        :is-loading="busy"
        @click="analyze"
      />
    </div>
    <p v-if="feature" class="text-sm text-n-slate-11">
      {{ t('SUPPORT_INSIGHTS.AI.NOTICE') }}
    </p>
    <p v-if="error" role="alert" class="text-sm text-n-ruby-11">{{ error }}</p>
    <div v-if="result" role="status" class="space-y-2">
      <h2 class="text-sm font-semibold">
        {{
          t('SUPPORT_INSIGHTS.AI.RESULT', {
            count: result.count,
            model: result.model,
          })
        }}
      </h2>
      <p
        v-if="typeof result.message === 'string'"
        class="text-sm whitespace-pre-wrap break-words"
      >
        {{ result.message }}
      </p>
      <template v-else>
        <p class="text-base font-medium break-words">
          {{ result.message.summary }}
        </p>
        <template v-for="(ratings, metric) in charts" :key="metric">
          <div v-if="result.message[metric]" class="py-2">
            <h3 class="text-sm font-medium">
              {{ t('SUPPORT_INSIGHTS.AI.' + metric) }}
            </h3>
            <div
              class="flex h-3 my-3 overflow-hidden rounded-full bg-n-alpha-2"
              aria-hidden="true"
            >
              <svg
                v-for="(color, rating) in ratings"
                :key="rating"
                class="h-full"
                :class="color"
                :width="
                  (100 * (result.message[metric][rating] || 0)) / result.count +
                  '%'
                "
              />
            </div>
            <div class="grid grid-cols-2 gap-2 text-xs lg:grid-cols-4">
              <span
                v-for="(color, rating) in ratings"
                :key="rating"
                class="flex items-center gap-1.5"
              >
                <span class="rounded-full size-2 shrink-0" :class="color" />
                {{ t('SUPPORT_INSIGHTS.AI.' + rating) }}
                <strong>{{ result.message[metric][rating] || 0 }}</strong>
              </span>
            </div>
          </div>
        </template>
        <div class="grid gap-3 lg:grid-cols-3">
          <section
            v-for="field in ['issues', 'replies', 'actions']"
            :key="field"
            class="min-w-0 p-4 rounded-lg bg-n-alpha-2"
          >
            <h3 class="mb-2 text-sm font-semibold">
              {{ t('SUPPORT_INSIGHTS.AI.' + field) }}
            </h3>
            <ul class="space-y-2 text-sm list-disc break-words ps-4">
              <li v-for="(item, i) in result.message[field]" :key="i">
                {{ item }}
              </li>
            </ul>
          </section>
        </div>
      </template>
    </div>
  </section>
</template>
