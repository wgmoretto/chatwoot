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
const { t } = useI18n();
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
    error.value = t('CAPTAIN_SETTINGS.API.ERROR');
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
          class="w-auto max-w-full mb-0"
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
      <p class="text-sm whitespace-pre-wrap break-words">
        {{ result.message }}
      </p>
    </div>
  </section>
</template>
