import { action } from "@ember/object";
import { withPluginApi } from "discourse/lib/plugin-api";

export default {
  name: "discourse-liuxu-custom-title",

  initialize() {
    withPluginApi((api) => {
      api.modifyClass(
        "controller:preferences/account",
        (Superclass) =>
          class extends Superclass {
            // The core control is a fixed dropdown of group/badge titles.
            // Replace it with the free-form field rendered by the
            // user-preferences-profile connector.
            get canSelectTitle() {
              return false;
            }

            @action
            save() {
              this.set(
                "newTitleInput",
                this.model?.title?.toString() ?? ""
              );
              return super.save(...arguments);
            }
          }
      );

      api.modifyClass(
        "controller:preferences/profile",
        (Superclass) =>
          class extends Superclass {
            get saveAttrNames() {
              const names = super.saveAttrNames;
              if (!names.includes("title")) {
                names.push("title");
              }
              return names;
            }
          }
      );
    });
  },
};
