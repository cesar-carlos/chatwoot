import { frontendURL } from 'dashboard/helper/URLHelper';
import SettingsWrapper from 'dashboard/routes/dashboard/settings/SettingsWrapper.vue';
import MediaLibrary from './MediaLibrary.vue';

export default {
  path: frontendURL('accounts/:accountId/settings/media-library'),
  component: SettingsWrapper,
  children: [
    {
      path: '',
      name: 'media_library',
      component: MediaLibrary,
      meta: { permissions: ['administrator'] },
    },
  ],
};
