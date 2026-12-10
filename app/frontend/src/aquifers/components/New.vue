/*
    Licensed under the Apache License, Version 2.0 (the "License");
    you may not use this file except in compliance with the License.
    You may obtain a copy of the License at

        http://www.apache.org/licenses/LICENSE-2.0

    Unless required by applicable law or agreed to in writing, software
    distributed under the License is distributed on an "AS IS" BASIS,
    WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
    See the License for the specific language governing permissions and
    limitations under the License.
*/

<template>
  <div>
    <Card class="container p-1">
      <template #header>
        <api-error v-if="error" :error="error"/>
      </template>

      <template #content>
        <div class="border-b mb-4 pb-2 pt-2">
          <div><h4>Add new Aquifer</h4></div>
        </div>

        <aquifer-form
          :isNew="true"
          :record="record"
          :fieldErrors="fieldErrors"
          @save="save"
          @cancel="navigateToView"
          />
      </template>
    </Card>
  </div>
</template>

<script>
import ApiService from '@/common/services/ApiService.js'
import APIErrorMessage from '@/common/components/APIErrorMessage.vue'
import AquiferForm from './Form.vue'
import { useCommonStore } from '@/stores/common.js'

export default {
  components: {
    'api-error': APIErrorMessage,
    'aquifer-form': AquiferForm
  },
  computed: {
    commonStore () { return useCommonStore() },
  },
  data () {
    return {
      error: undefined,
      fieldErrors: {},
      record: {
        resources: [],
        effective_date: '9999-12-31T23:59:59.999Z'
      }
    }
  },
  methods: {
    navigateToView () {
      this.$router.push({ name: 'aquifers-home' })
    },
    handleSuccess ({ data }) {
      // TODO: Figure out whether new aquifers need to allow shapefile uploads
      // Right now it only allows normal files
      if (this.commonStore.files.length > 0) {
        this.commonStore.uploadFiles({
          documentType: 'aquifers',
          recordId: data.aquifer_id
        }).then(() => {
          this.commonStore.fileUploadSucceeded()
          this.$router.push({ name: 'aquifers-view', params: { id: data.aquifer_id } })
        }).catch((error) => {
          this.commonStore.fileUploadFail()
          console.error(error)
        })
      } else {
        this.$router.push({ name: 'aquifers-view', params: { id: data.aquifer_id } })
      }
    },
    handleError (error) {
      if (error.response) {
        if (error.response.status === 400) {
          this.fieldErrors = error.response.data
        } else {
          this.error = error.response
        }
      } else {
        this.error = error.message
      }
    },
    save () {
      this.showSaveSuccess = false
      this.fieldErrors = {}
      ApiService.post('aquifers', this.record)
        .then(this.handleSuccess)
        .catch(this.handleError)
    }
  }
}
</script>
