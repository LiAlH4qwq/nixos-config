import Component from "@glimmer/component";
import DTextField from "discourse/ui-kit/d-text-field";
import { i18n } from "discourse-i18n";

export default class LiuxuCustomTitle extends Component {
  <template>
    <div
      class="control-group pref-custom-title"
      data-setting-name="user-title"
    >
      <label class="control-label" for="liuxu-custom-title">
        {{i18n "user.title.title"}}
      </label>
      <div class="controls">
        <DTextField
          @classNames="input-xxlarge"
          @id="liuxu-custom-title"
          @maxlength="255"
          @value={{@outletArgs.model.title}}
        />
      </div>
      <div class="instructions">
        {{i18n "user.title.instructions"}}
      </div>
    </div>
  </template>
}
