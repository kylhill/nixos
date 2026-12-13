{
  outputs = _: {
    homeConfigurations = {
      good.activationPackage.drvPath = "good-home";
      unrelated = throw "unselected home forced";
    };
    nixosConfigurations = {
      fixture.config.assertions = [ ];
      broken.config.assertions = [
        {
          assertion = false;
          message = "fixture assertion failure";
        }
      ];
    };
  };
}
