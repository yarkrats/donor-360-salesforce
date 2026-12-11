const { jestConfig } = require('@salesforce/sfdx-lwc-jest/config');

module.exports = {
    ...jestConfig,
    moduleNameMapper: {
        ...jestConfig.moduleNameMapper,
        // Platform modules that sfdx-lwc-jest has no stub for.
        '^lightning/navigation$': '<rootDir>/jest-mocks/lightning/navigation',
        '^lightning/platformUtilityBarApi$': '<rootDir>/jest-mocks/lightning/platformUtilityBarApi'
    },
    modulePathIgnorePatterns: ['<rootDir>/.localdevserver']
};
