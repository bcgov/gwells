import { useCommonStore } from '@/stores/common.js'

export default (to, from) => {
  const commonStore = useCommonStore()
  const auth = commonStore.keycloak
  const app = to.meta && to.meta.app
  if (to.matched.some(record => record.meta.edit)) {
    if (auth && auth.authenticated && commonStore.userRoles[app].edit) {
      // if token is expired, send user back to home
      // otherwise, continue to next route
      if (auth.isTokenExpired()) {
        return { name: 'SearchHome' }
      } else {
        return
      }
    } else {
      // no auth credentials
      return { name: 'SearchHome' }
    }
  } else if (to.matched.some(record => record.meta.view)) {
    if (auth && auth.authenticated && commonStore.userRoles[app].view) {
      // if token is expired, send user back to home
      // otherwise, continue to next route
      if (auth.isTokenExpired()) {
        return { name: 'SearchHome' }
      } else {
        return
      }
    } else {
      // no auth credentials
      return { name: 'SearchHome' }
    }
  } else {
    return { name: 'SearchHome' }
  }
}
