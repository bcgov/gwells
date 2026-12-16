<template>
  <div class="card mb-4" ref="noteSection">
    <div class="card-body p-2 p-md-3">
      <h6 class="card-title" id="notesSectionTitle">Notes</h6>
      <div class="mt-4 mb-6" v-if="commonStore.userRoles.registry.edit">
        <Form @submit="noteSubmitHandler" @reset="noteCancelHandler">
          <div class="flex flex-col gap-2" id="noteInputGroup" label="Add a note:" label-for="noteInput">
            <Textarea id="noteInput" v-model="noteInput" :rows="3" :max-rows="6" :disabled="submitLoading"/>
          </div>
          <div class="flex items-center gap-3">
            <Button
              type="submit"
              label="Save"
              :disabled="!noteInput || submitLoading"
              ref="noteInputSaveBtn"
            />
            <Button
              type="reset"
              label="Cancel"
              severity="secondary"
              :disabled="!noteInput"
              ref="noteInputCancelBtn"
            />
            <p class="font-bold text-count" :class="{ 'text-red-500': invalidNewNoteLength }">
              {{ noteInput?.length || 0 }}/{{ maxNoteLength }}
            </p>
          </div>
          <Message
            class="mt-4"
            severity="success"
            closable
            v-if="submitSuccess"
            @close="submitSuccess=false">Note added.</Message>
          <Dialog
            v-model:visible="confirmSubmitModal"
            center
            modal
            header="Confirm save"
            @show="focusSubmitModal">
            Are you sure you want to save this note?
            <template #footer>
              <Button
                label="Save"
                @click="confirmSubmitModal=false;noteSubmit()"
                ref="confirmSubmitConfirmBtn"/>
              <Button
                label="Cancel"
                severity="secondary"
                @click="confirmSubmitModal=false"/>
            </template>
          </Dialog>
          <Dialog
            v-model:visible="confirmCancelModal"
            center
            modal
            header="Confirm cancel"
            @show="focusCancelModal">
            Your note is not saved. Are you sure you want to discard your changes?
            <template #footer>
              <Button label="Cancel" severity="secondary" @click="confirmCancelModal=false" ref="cancelSubmitCancelBtn"/>
              <Button label="Discard" severity="danger" @click="confirmCancelModal=false;noteReset()"/>
            </template>
          </Dialog>
          <!-- Delete Note Modal  -->
          <Dialog
            v-model:visible="confirmDeleteModal"
            center
            modal
            header="Confirm Deletion"
            @show="focusDeleteModal">
            <p>Are you sure you want to delete this note?</p>
            <div v-if="activeNote" class="">
              <p class="font-bold wb">"{{activeNote.note}}"</p>
            </div>
            <template #footer>
              <div class="buttons">
                <Button label="Cancel" severity="secondary" @click="confirmDeleteModal=false" ref="cancelDeleteBtn"/>
                <Button label="Delete" severity="danger" @click="confirmDeleteModal=false;deleteNote()"/>
              </div>
            </template>
          </Dialog>
          <!-- Edit Modal -->
          <Dialog
            v-model:visable="confirmEditNoteModal"
            center
            modal
            header="Editing Note"
            @show="focusEditNoteModal">
            <div>
              <Textarea id="editNoteTextArea" v-model="noteContentEdit" placeholder="Edit Note..." :rows="4" autoResize/>
              <p class="font-bold text-count" :class="[invalidEditNoteLength ? 'error': '']">
              {{ noteContentEdit.length }}/{{ maxNoteLength }}
              </p>
            </div>
            <template #footer>
              <div class="buttons">
                <Button label="Cancel" severity="secondary" @click="confirmEditNoteModal=false" ref="cancelEditNoteCancelBtn"/>
                <Button label="Submit" :disabled="invalidEditNoteLength || !noteContentEdit" @click="notePatchHandle()"/>
              </div>
            </template>
          </Dialog>
        </Form>
      </div>
      <div id="notesList" ref="notes">
        <div v-if="!notes || !notes.length">
          <div>No notes for this person.</div>
        </div>
        <div class="mt-12 p-6 border border-gray-200 rounded-lg" v-if="notes && notes.length">
          <div
            class="flex items-center justify-between w-full p-[0.5em] rounded-[4pt] transition-colors duration-200 hover:bg-[#F8F8F8]"
            v-for="(note, index) in notes" :key="`note ${index}`" :id="`person-note-${index}`">
            <p>
              <span class="font-bold">{{ note.author }}</span>
              {{ DateTime(note.date).toLocaleString(DateTime.DATETIME_FULL) }}:
              {{ note.note }}
            </p>
            <div class="flex ml-[0.5em] w-auto">
              <Button
                icon="fa fa-edit"
                label="Edit"
                :disabled="commonStore.keycloak.idTokenParsed.display_name !== note.author"
                @click="noteEditHandler(note)"
                size="small"/>
              <Button
                label="&#x2715;"
                :disabled="!commonStore.userRoles.registry.admin && commonStore.keycloak.idTokenParsed.display_name !== note.author"
                @click="noteDeleteHandler(note)"
                size="small"
                severity="danger"/>
            </div>
          </div>
        </div>
      </div>
    </div>
  </div>
</template>

<script>
import { useCommonStore } from '@/stores/common'
import smoothScroll from 'smoothscroll'
import { DateTime } from 'luxon';

import ApiService from '@/common/services/ApiService.js'
import { useRegistryStore } from '@/stores/registry.js'

export default {
  name: 'PersonNotes',
  data () {
    return {
      registryStore: useRegistryStore(),
      noteInput: '',
      submitLoading: false,
      submitSuccess: false,
      submitError: false,
      confirmEditNoteModal: false,
      confirmSubmitModal: false,
      confirmCancelModal: false,
      confirmDeleteModal: false,
      noteContentEdit: '',
      activeNote: null,
      maxNoteLength: 900
    }
  },
  computed: {
    currentDriller () { return this.registryStore.currentDriller },
    notes () {
      if (this.currentDriller && this.currentDriller.notes) {
        return this.currentDriller.notes
      }
      return []
    },
    invalidNewNoteLength () { return this.noteInput.length > this.maxNoteLength },
    invalidEditNoteLength () { return this.noteContentEdit.length > this.maxNoteLength },
    commonStore () { return useCommonStore() }
  },
  methods: {
    noteSubmit () {
      // submit the note as a post request, triggered after confirming via popup
      this.submitSuccess = false
      this.submitError = false
      this.submitLoading = true
      ApiService.post(`drillers/${this.currentDriller.person_guid}/notes`, { note: this.noteInput })
        .then((response) => {
          const notes = this.$refs.noteSection
          this.noteReset()
          this.submitLoading = false
          this.submitSuccess = true
          smoothScroll(notes, 1000)
          this.$emit('updated')
        }).catch((e) => {
          this.submitLoading = false
          this.submitError = e.response.data
        })
    },
    noteEditHandler (note) {
      const editRegexChromium = /^\(Edited \d{1,2}\/\d{1,2}\/\d{4}, \d{1,2}:\d{2}:\d{2} (AM|PM)\)\s/
      const editRegexFirefox = /^\(Edited \d{4}-\d{1,2}-\d{1,2}, \d{1,2}:\d{2}:\d{2} (a.m.|p.m.)\)\s/
      this.noteContentEdit = note.note.replace(editRegexChromium, '')
      this.noteContentEdit = this.noteContentEdit.replace(editRegexFirefox, '')
      this.activeNote = note
      this.confirmEditNoteModal = true
    },
    noteDeleteHandler (note) {
      this.activeNote = note
      this.confirmDeleteModal = true
    },
    noteCancelDeleteHandler () {
      this.activeNote = null
    },
    focusEditNoteModal () {
      this.$refs.cancelEditNoteCancelBtn.$el.focus()
    },
    focusDeleteModal () {
      this.$refs.cancelDeleteBtn.$el.focus()
    },
    deleteNote () {
      ApiService.delete(`drillers/${this.currentDriller.person_guid}/notes`, this.activeNote.person_note_guid)
        .then(() => {
          this.activeNote = null
          this.alertText = 'Note deleted.'
          this.submitSuccess = true
          this.$emit('updated')
        })
        .catch((e) => {
          this.errorHandler(e)
        })
    },
    notePatchHandle () {
      const updatedNote = `(Edited ${new Date().toLocaleString()}) ` + this.noteContentEdit
      ApiService.patch(`drillers/${this.currentDriller.person_guid}/notes`, this.activeNote.person_note_guid, { note: updatedNote })
        .then(() => {
          this.noteReset()
          this.activeNote = null
          this.noteContentEdit = ''
          this.confirmEditNoteModal = false
          this.alertText = 'Note updated.'
          this.submitSuccess = true
          this.$emit('updated')
        })
        .catch((e) => {
          this.errorHandler(e)
        })
    },
    errorHandler (e) {
      this.submitLoading = false
      if (e.response.status === 500) { this.submitError = 'Service unavailable - try again later' } else { this.submitError = e.response.data }
      alert(`An error has occured:\n\n${this.submitError}`)
    },
    noteReset () {
      this.submitSuccess = false
      this.submitError = false
      this.submitLoading = false
      this.noteInput = ''
    },
    noteSubmitHandler () {
      // trigger popup to confirm submit
      this.confirmSubmitModal = true
    },
    noteCancelHandler () {
      // trigger popup to confirm discard note
      this.confirmCancelModal = true
    },
    focusCancelModal () {
      // focus the "cancel" button in the confirm discard popup
      this.$refs.cancelSubmitCancelBtn.$el.focus()
    },
    focusSubmitModal () {
      // focus the "submit" button in the confirm save note popup
      this.$refs.confirmSubmitConfirmBtn.$el.focus()
    }
  }
}
</script>

<style lang="scss">
.buttons button:last-child {
  margin-left: 0.5em;
}
.error {
  color: red;
}
.text-count {
  width: 100%;
  text-align: right;
  padding: 0.5em 1em 0 0;
}
</style>
