<script setup lang="ts">
import DefaultTheme from 'vitepress/theme'

const { Layout } = DefaultTheme
</script>

<template>
  <Layout>
    <template #home-hero-info-before>
      <div class="hero-banner-container">
        <img src="/banner.svg" alt="fquery banner" class="hero-banner-image" />
      </div>
    </template>
  </Layout>
</template>
